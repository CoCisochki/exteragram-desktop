#include "flutter_bridge/bridge_controller.h"
#include "flutter_bridge/bridge_frame_push.h"

#include "api/api_editing.h"
#include "base/random.h"
#include "calls/calls_emoji_fingerprint.h"
#include "data/data_forum_icons.h"
#include "data/data_msg_id.h"
#include "data/data_photo.h"
#include "data/data_photo_media.h"
#include "data/data_statistics.h"
#include "data/data_statistics_chart.h"
#include "data/data_statistics_lists.h"
#include "data/data_web_page.h"
#include "history/history.h"
#include "history/history_item.h"
#include "history/history_item_components.h"
#include "storage/storage_account.h"
#include <tgcalls/desktop_capturer/DesktopCaptureSourceManager.h>

#include <cstring>

#include "flutter_bridge/bridge_common.h"

namespace FlutterBridge::detail {

namespace {

struct GroupCallVideoEntry {
	rpl::lifetime lifetime;
	crl::time lastEmitMs = 0;
};

QByteArray gGroupCallEmojiHash;
std::set<std::string> gActiveGroupCallTextureKeys;

QString GroupMuteStateString(Calls::MuteState st) {
	using M = Calls::MuteState;
	switch (st) {
	case M::Active: return u"active"_q;
	case M::PushToTalk: return u"push_to_talk"_q;
	case M::ForceMuted: return u"force_muted"_q;
	case M::RaisedHand: return u"raised_hand"_q;
	default: return u"muted"_q;
	}
}

QString GroupCallStateString(Calls::GroupCall::State st) {
	using S = Calls::GroupCall::State;
	switch (st) {
	case S::Creating: return u"creating"_q;
	case S::Waiting: return u"waiting"_q;
	case S::Joining: return u"joining"_q;
	case S::Connecting: return u"connecting"_q;
	case S::Joined: return u"joined"_q;
	case S::HangingUp: return u"ending"_q;
	default: return u"ended"_q;
	}
}

QJsonArray SerializeDeviceArray(const std::vector<Webrtc::DeviceInfo> &list) {
	QJsonArray arr;
	for (const auto &d : list) {
		if (d.inactive) {
			continue;
		}
		QJsonObject o;
		o[u"id"_q] = d.id;
		o[u"name"_q] = d.name;
		arr.append(o);
	}
	return arr;
}

} // namespace

void ResetGroupCallTextureSlots() {
	for (const auto &key : gActiveGroupCallTextureKeys) {
		ReleaseGpuTextureSlot(key);
	}
	gActiveGroupCallTextureKeys.clear();
}

// ---------------------------------------------------------------------------
// 4D. Calls, Group Voice Chats & Media Devices
// ---------------------------------------------------------------------------

void CoreBridgeController::LoadMediaDevices() {
	if (!_mediaDevicesSubscribed) {
		_mediaDevicesSubscribed = true;
		auto &dev = Core::App().mediaDevices();
		dev.devicesValue(Webrtc::DeviceType::Playback
		) | rpl::on_next([this](std::vector<Webrtc::DeviceInfo> list) {
			_playbackDevices = std::move(list);
			EmitMediaDevicesState();
		}, _mediaDevicesLifetime);
		dev.devicesValue(Webrtc::DeviceType::Capture
		) | rpl::on_next([this](std::vector<Webrtc::DeviceInfo> list) {
			_captureDevices = std::move(list);
			EmitMediaDevicesState();
		}, _mediaDevicesLifetime);
		dev.devicesValue(Webrtc::DeviceType::Camera
		) | rpl::on_next([this](std::vector<Webrtc::DeviceInfo> list) {
			_cameraDevices = std::move(list);
			EmitMediaDevicesState();
		}, _mediaDevicesLifetime);
	}
	EmitMediaDevicesState();
}

void CoreBridgeController::EmitMediaDevicesState() {
	const auto &s = Core::App().settings();
	QJsonObject out;
	out[u"playback"_q] = SerializeDeviceArray(_playbackDevices);
	out[u"capture"_q] = SerializeDeviceArray(_captureDevices);
	out[u"camera"_q] = SerializeDeviceArray(_cameraDevices);
	out[u"playbackId"_q] = s.playbackDeviceId();
	out[u"captureId"_q] = s.captureDeviceId();
	out[u"cameraId"_q] = s.cameraDeviceId();
	out[u"callPlaybackId"_q] = s.callPlaybackDeviceId();
	out[u"callCaptureId"_q] = s.callCaptureDeviceId();
	PostJsonEvent("media_devices_state", ToUtf8Json(out));
}

void CoreBridgeController::SetMediaDevice(
		const std::string &kindUtf8,
		const std::string &deviceIdUtf8) {
	auto &s = Core::App().settings();
	const auto id = QString::fromStdString(deviceIdUtf8);
	if (kindUtf8 == "playback") {
		s.setPlaybackDeviceId(id);
		s.setCallPlaybackDeviceId(QString());
	} else if (kindUtf8 == "capture") {
		s.setCaptureDeviceId(id);
		s.setCallCaptureDeviceId(QString());
	} else if (kindUtf8 == "camera") {
		s.setCameraDeviceId(id);
	} else if (kindUtf8 == "call_playback") {
		s.setCallPlaybackDeviceId(id);
	} else if (kindUtf8 == "call_capture") {
		s.setCallCaptureDeviceId(id);
	}
	Core::App().saveSettingsDelayed();
	EmitMediaDevicesState();
}

void CoreBridgeController::CallToggleCamera(bool enabled) {
	if (auto *call = Core::App().calls().currentCall()) {
		call->toggleCameraSharing(enabled);
		EmitCallState(call, call->state(), call->muted());
	}
}

void CoreBridgeController::CallSetVolume(int32_t percent) {
	if (auto *call = Core::App().calls().currentCall()) {
		call->setPlaybackVolume(std::clamp(percent, 0, 200));
		EmitCallState(call, call->state(), call->muted());
	}
}

void CoreBridgeController::JoinGroupCall(int64_t peerIdRaw) {
	if (!_session || peerIdRaw == 0) {
		return;
	}
	auto *peer = _session->data().peerLoaded(
		PeerId(static_cast<uint64>(peerIdRaw)));
	if (!peer) {
		return;
	}
	if (!peer->groupCall() && !peer->canManageGroupCall()) {
		QJsonObject out;
		out[u"ok"_q] = false;
		out[u"action"_q] = u"join_group_call"_q;
		out[u"error"_q] = u"No active voice chat and insufficient permission to start one"_q;
		PostJsonEvent("wave4_action_result", ToUtf8Json(out));
		return;
	}
	Core::App().calls().startOrJoinGroupCallHeadless(peer);
}

void CoreBridgeController::BindActiveGroupCall(Calls::GroupCall *call) {
	ResetGroupCallTextureSlots();
	_groupCallLifetime.destroy();
	_groupCallRealLifetime.destroy();
	_groupCallVideoLifetime.destroy();
	_groupCallInviteLink.clear();
	gGroupCallEmojiHash.clear();
	if (!call) {
		QJsonObject off;
		off[u"active"_q] = false;
		PostJsonEvent("group_call_state", ToUtf8Json(off));
		return;
	}
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	auto *tracksMap = _groupCallVideoLifetime.make_state<
		std::map<std::string, GroupCallVideoEntry>>();

	const auto bindVideoTrack = [this, alive, capturedSession, call, tracksMap](
			const Calls::VideoEndpoint &endpoint,
			const std::unique_ptr<Calls::GroupCall::VideoTrack> &vt) {
		if (!endpoint.peer || endpoint.id.empty() || !vt) {
			return;
		}
		const auto trackKey = std::to_string(endpoint.peer->id.value)
			+ ":" + endpoint.id;
		const auto channelKey = "frame:gcall:" + trackKey;
		auto *track = Calls::GroupCall::TrackPointer(vt).get();
		if (endpoint.peer != call->joinAs()) {
			call->requestVideoQuality(
				endpoint,
				Calls::Group::VideoQuality::Medium);
		}
		auto &entry = (*tracksMap)[trackKey];
		entry.lifetime.destroy();
		entry.lastEmitMs = 0;
		track->renderNextFrame() | rpl::on_next([
				this,
				alive,
				capturedSession,
				call,
				tracksMap,
				track,
				trackKey,
				channelKey] {
			if (!*alive
					|| _session != capturedSession
					|| Core::App().calls().currentGroupCall() != call) {
				return;
			}
			const auto it = tracksMap->find(trackKey);
			if (it == tracksMap->end()) {
				track->markFrameShown();
				return;
			}
			if (!FlutterBridge::IsHostWindowActive()) {
				track->markFrameShown();
				return;
			}
			const auto now = crl::now();
			const auto sz = track->frameSize();
			if (sz.isEmpty() || (now - it->second.lastEmitMs) < 50) {
				track->markFrameShown();
				return;
			}
			QSize target = sz;
			if (target.width() > 480) {
				target = QSize(
					480,
					std::max(1, (sz.height() * 480) / target.width()));
			}
			QImage img = track->frame(Webrtc::FrameRequest{
				.resize = target,
				.outer = target,
			});
			track->markFrameShown();
			if (!img.isNull()) {
				it->second.lastEmitMs = now;
				gActiveGroupCallTextureKeys.insert(channelKey);
				EmitRgbaFrameUnified(channelKey, std::move(img), 480, true);
			}
		}, entry.lifetime);
	};

	for (const auto &[endpoint, vt] : call->activeVideoTracks()) {
		bindVideoTrack(endpoint, vt);
	}
	call->videoStreamActiveUpdates() | rpl::on_next([
			this,
			alive,
			capturedSession,
			call,
			tracksMap,
			bindVideoTrack](const Calls::VideoStateToggle &update) {
		if (!update.endpoint.peer || update.endpoint.id.empty()) {
			return;
		}
		const auto trackKey = std::to_string(update.endpoint.peer->id.value)
			+ ":" + update.endpoint.id;
		if (!update.value) {
			tracksMap->erase(trackKey);
			const auto channelKey = "frame:gcall:" + trackKey;
			gActiveGroupCallTextureKeys.erase(channelKey);
			ReleaseGpuTextureSlot(channelKey);
			EmitGroupCallState();
			return;
		}
		const auto ep = update.endpoint;
		crl::on_main([this, alive, capturedSession, call, ep, bindVideoTrack] {
			if (!*alive
					|| _session != capturedSession
					|| Core::App().calls().currentGroupCall() != call) {
				return;
			}
			const auto &tracks = call->activeVideoTracks();
			const auto it = tracks.find(ep);
			if (it != tracks.end()) {
				bindVideoTrack(ep, it->second);
			}
			EmitGroupCallState();
		});
	}, _groupCallVideoLifetime);

	call->emojiHashValue() | rpl::on_next([this](const QByteArray &hash) {
		gGroupCallEmojiHash = hash;
		EmitGroupCallState();
	}, _groupCallVideoLifetime);

	call->errors() | rpl::on_next([this](Calls::Group::Error err) {
		using E = Calls::Group::Error;
		QString msg = u"Voice chat error"_q;
		switch (err) {
		case E::NoCamera: msg = u"No camera found"_q; break;
		case E::CameraFailed: msg = u"Failed to start camera"_q; break;
		case E::ScreenFailed: msg = u"Failed to start screen sharing"_q; break;
		case E::MutedNoCamera: msg = u"Camera is disabled while muted"_q; break;
		case E::MutedNoScreen: msg = u"Screen sharing is disabled while muted"_q; break;
		case E::DisabledNoCamera: msg = u"Camera sharing is not allowed in this voice chat"_q; break;
		case E::DisabledNoScreen: msg = u"Screen sharing is not allowed in this voice chat"_q; break;
		}
		QJsonObject out;
		out[u"ok"_q] = false;
		out[u"action"_q] = u"group_call"_q;
		out[u"error"_q] = msg;
		PostJsonEvent("wave4_action_result", ToUtf8Json(out));
	}, _groupCallLifetime);
	rpl::combine(
		call->stateValue(),
		call->mutedValue(),
		call->isSharingCameraValue(),
		call->isSharingScreenValue()
	) | rpl::on_next([this](
			Calls::GroupCall::State,
			Calls::MuteState,
			bool,
			bool) {
		EmitGroupCallState();
	}, _groupCallLifetime);

	call->real() | rpl::on_next([this](not_null<Data::GroupCall*> real) {
		_groupCallRealLifetime.destroy();
		real->requestParticipants();
		real->titleValue() | rpl::on_next([this](const QString &) {
			EmitGroupCallState();
		}, _groupCallRealLifetime);
		real->recordStartDateChanges() | rpl::on_next([this](TimeId) {
			EmitGroupCallState();
		}, _groupCallRealLifetime);
		real->participantsReloaded() | rpl::on_next([this] {
			EmitGroupCallState();
		}, _groupCallRealLifetime);
		real->participantUpdated() | rpl::on_next([this](const Data::GroupCall::ParticipantUpdate &) {
			EmitGroupCallState();
		}, _groupCallRealLifetime);
	}, _groupCallLifetime);
	EmitGroupCallState();
}

void CoreBridgeController::EmitGroupCallState() {
	auto *call = Core::App().calls().currentGroupCall();
	if (!call) {
		QJsonObject off;
		off[u"active"_q] = false;
		PostJsonEvent("group_call_state", ToUtf8Json(off));
		return;
	}
	auto *real = call->lookupReal();
	const auto st = call->state();
	const bool isEnded = (st == Calls::GroupCall::State::Ended
		|| st == Calls::GroupCall::State::Failed
		|| st == Calls::GroupCall::State::FailedHangingUp);
	QJsonObject out;
	out[u"active"_q] = !isEnded;
	out[u"peerId"_q] = QString::number(call->peer()->id.value);
	out[u"peerName"_q] = call->peer()->name();
	out[u"title"_q] = real ? real->title() : call->peer()->name();
	out[u"state"_q] = GroupCallStateString(call->state());
	out[u"muteState"_q] = GroupMuteStateString(call->muted());
	out[u"cameraSharing"_q] = call->isSharingCamera();
	out[u"screenSharing"_q] = call->isSharingScreen();
	out[u"noiseSuppression"_q] =
		Core::App().settings().groupCallNoiseSuppression();
	out[u"canManage"_q] = call->canManage();
	out[u"participantsCount"_q] = real ? real->fullCount() : 0;
	out[u"isRecording"_q] = real ? (real->recordStartDate() != 0) : false;
	out[u"recordStartDate"_q] = real
		? static_cast<qint64>(real->recordStartDate())
		: 0;
	out[u"recordVideo"_q] = real ? real->recordVideo() : false;
	out[u"joinMuted"_q] = real ? real->joinMuted() : false;
	out[u"canChangeJoinMuted"_q] = real
		&& !call->conference()
		&& !call->rtmp()
		&& !call->peer()->isUser()
		&& real->canChangeJoinMuted();
	out[u"inviteLink"_q] = _groupCallInviteLink;

	QJsonArray fpArr;
	if (gGroupCallEmojiHash.size() >= 32) {
		const auto emojis = Calls::ComputeEmojiFingerprint(
			bytes::make_span(gGroupCallEmojiHash).subspan(0, 32));
		for (const auto &e : emojis) {
			if (e) {
				fpArr.append(e->text());
			}
		}
	}
	out[u"emojiFingerprint"_q] = fpArr;

	QJsonArray videoArr;
	for (const auto &[endpoint, vt] : call->activeVideoTracks()) {
		if (!endpoint.peer || endpoint.id.empty()) {
			continue;
		}
		QJsonObject vo;
		vo[u"peerId"_q] = QString::number(endpoint.peer->id.value);
		vo[u"endpoint"_q] = QString::fromStdString(endpoint.id);
		vo[u"type"_q] = (endpoint.type == Calls::VideoEndpointType::Screen)
			? u"screen"_q
			: u"camera"_q;
		videoArr.append(vo);
	}
	out[u"activeVideoEndpoints"_q] = videoArr;

	QJsonArray pArr;
	if (real) {
		int limit = 0;
		for (const auto &part : real->participants()) {
			if (++limit > 80) break;
			QJsonObject po;
			po[u"peerId"_q] = QString::number(part.peer->id.value);
			po[u"name"_q] = part.peer->name();
			po[u"colorIndex"_q] = static_cast<int>(part.peer->colorIndex());
			po[u"initials"_q] = PeerInitials(part.peer->name());
			po[u"hasAvatar"_q] = part.peer->hasUserpic();
			po[u"muted"_q] = part.muted;
			po[u"speaking"_q] = part.speaking;
			po[u"raisedHand"_q] = (part.raisedHandRating != 0);
			po[u"volume"_q] = part.volume;
			po[u"canSelfUnmute"_q] = part.canSelfUnmute;
			po[u"mutedByMe"_q] = part.mutedByMe;
			po[u"videoJoined"_q] = part.videoJoined;
			const auto &camEp = part.cameraEndpoint();
			const auto &scrEp = part.screenEndpoint();
			const auto &vidEp = !scrEp.empty() ? scrEp : camEp;
			po[u"videoEndpoint"_q] = QString::fromStdString(vidEp);
			po[u"role"_q] = part.speaking
				? u"speaking"_q
				: (!part.muted
					? u"speaker"_q
					: (part.raisedHandRating != 0
						? u"raised_hand"_q
						: u"listener"_q));
			pArr.append(po);
		}
	}
	out[u"participants"_q] = pArr;
	PostJsonEvent("group_call_state", ToUtf8Json(out));
	if (isEnded) {
		ResetGroupCallTextureSlots();
	}
}

void CoreBridgeController::GroupCallAction(const std::string &jsonUtf8) {
	auto *call = Core::App().calls().currentGroupCall();
	if (!call) {
		return;
	}
	const auto doc = QJsonDocument::fromJson(QByteArray::fromStdString(jsonUtf8));
	if (!doc.isObject()) {
		return;
	}
	const auto o = doc.object();
	const auto action = o.value(u"action"_q).toString();
	using M = Calls::MuteState;
	if (action == u"mute"_q) {
		call->setMutedAndUpdate(M::Muted);
	} else if (action == u"unmute"_q) {
		call->setMutedAndUpdate(M::Active);
	} else if (action == u"raise_hand"_q) {
		call->setMutedAndUpdate(M::RaisedHand);
	} else if (action == u"toggle_camera"_q) {
		call->toggleVideo(!call->isSharingCamera());
	} else if (action == u"toggle_screen_share"_q) {
		if (call->isSharingScreen()) {
			call->toggleScreenSharing(std::nullopt);
		} else if (!call->emitShareScreenError()) {
			QString deviceId = o.value(u"deviceId"_q).toString().trimmed();
			if (deviceId.isEmpty()) {
				if (const auto uniq =
						Core::App().mediaDevices().uniqueDesktopCaptureSource()) {
					deviceId = *uniq;
				} else {
					auto mgr = tgcalls::DesktopCaptureSourceManager(
						tgcalls::DesktopCaptureType::Screen);
					const auto sources = mgr.sources();
					if (!sources.empty()) {
						deviceId = QString::fromStdString(
							sources.front().deviceIdKey());
					}
				}
			}
			if (!deviceId.isEmpty()) {
				call->toggleScreenSharing(
					deviceId,
					o.value(u"withAudio"_q).toBool(false));
			}
		}
	} else if (action == u"set_noise_suppression"_q) {
		const bool enabled = o.value(u"enabled"_q).toBool(true);
		Core::App().settings().setGroupCallNoiseSuppression(enabled);
		call->setNoiseSuppression(enabled);
		Core::App().saveSettingsDelayed();
		EmitGroupCallState();
	} else if (action == u"kick_participant"_q && _session) {
		const auto pid = o.value(u"peerId"_q).toString().toULongLong();
		if (auto *p = _session->data().peerLoaded(PeerId(pid))) {
			if (call->conference()) {
				if (auto *u = p->asUser()) {
					call->removeConferenceParticipants({ peerToUser(u->id) });
				}
			} else if (auto *chat = call->peer()->asChat()) {
				_session->api().chatParticipants().kick(chat, p);
			} else if (auto *channel = call->peer()->asChannel()) {
				ChatRestrictionsInfo rights;
				if (auto *u = p->asUser(); u && channel->mgInfo) {
					const auto it = channel->mgInfo->lastRestricted.find(u);
					if (it != channel->mgInfo->lastRestricted.cend()) {
						rights = it->second.rights;
					}
				}
				_session->api().chatParticipants().kick(channel, p, rights);
			}
		}
	} else if (action == u"allow_speak"_q && _session) {
		const auto pid = o.value(u"peerId"_q).toString().toULongLong();
		if (auto *p = _session->data().peerLoaded(PeerId(pid))) {
			call->toggleMute({
				.peer = p,
				.mute = false,
				.locallyOnly = false,
			});
		}
	} else if (action == u"mute_local"_q && _session) {
		const auto pid = o.value(u"peerId"_q).toString().toULongLong();
		if (auto *p = _session->data().peerLoaded(PeerId(pid))) {
			call->toggleMute({
				.peer = p,
				.mute = o.value(u"mute"_q).toBool(true),
				.locallyOnly = true,
			});
		}
	} else if (action == u"hangup"_q) {
		call->hangup();
	} else if (action == u"discard"_q) {
		call->discard();
	} else if (action == u"set_title"_q) {
		call->changeTitle(o.value(u"title"_q).toString().trimmed());
	} else if (action == u"mute_participant"_q && _session) {
		const auto pid = o.value(u"peerId"_q).toString().toULongLong();
		if (auto *p = _session->data().peerLoaded(PeerId(pid))) {
			call->toggleMute({
				.peer = p,
				.mute = o.value(u"mute"_q).toBool(true),
				.locallyOnly = o.value(u"locallyOnly"_q).toBool(false),
			});
		}
	} else if (action == u"set_participant_volume"_q && _session) {
		const auto pid = o.value(u"peerId"_q).toString().toULongLong();
		if (auto *p = _session->data().peerLoaded(PeerId(pid))) {
			call->changeVolume({
				.peer = p,
				.volume = std::clamp(o.value(u"volume"_q).toInt(10000), 0, 20000),
				.finalized = true,
				.locallyOnly = true,
			});
		}
	} else if (action == u"toggle_recording"_q) {
		auto *real = call->lookupReal();
		const bool currentlyRecording = real && (real->recordStartDate() != 0);
		const bool enabled = o.contains(u"enabled"_q)
			? o.value(u"enabled"_q).toBool(!currentlyRecording)
			: !currentlyRecording;
		const QString title = o.value(u"title"_q).toString().trimmed();
		const bool video = o.value(u"video"_q).toBool(false);
		const bool videoPortrait = o.value(u"videoPortrait"_q).toBool(false);
		call->toggleRecording(enabled, title, video, videoPortrait);
	} else if (action == u"export_invite"_q && _session) {
		auto *real = call->lookupReal();
		const auto fallbackPeerInvite = [call]() -> QString {
			if (auto *ch = call->peer()->asChannel()) {
				if (!ch->username().isEmpty()) {
					return u"https://t.me/"_q + ch->username();
				}
				if (!ch->inviteLink().isEmpty()) {
					return ch->inviteLink();
				}
			} else if (auto *chat = call->peer()->asChat()) {
				if (!chat->inviteLink().isEmpty()) {
					return chat->inviteLink();
				}
			}
			return QString();
		};
		const auto emitInvite = [this](const QString &link, const QString &err) {
			if (!link.isEmpty()) {
				_groupCallInviteLink = link;
			}
			QJsonObject res;
			res[u"link"_q] = link;
			res[u"error"_q] = err;
			PostJsonEvent("group_call_invite", ToUtf8Json(res));
			EmitGroupCallState();
		};
		if (!real) {
			const auto fb = fallbackPeerInvite();
			emitInvite(fb, fb.isEmpty() ? u"NO_ACTIVE_GROUP_CALL"_q : QString());
			return;
		}
		const auto alive = _aliveToken;
		auto *capturedSession = _session;
		using Flag = MTPphone_ExportGroupCallInvite::Flag;
		const bool canSelfUnmute = o.value(u"canSelfUnmute"_q).toBool(false);
		_session->api().request(MTPphone_ExportGroupCallInvite(
			MTP_flags(canSelfUnmute ? Flag::f_can_self_unmute : Flag(0)),
			real->input()
		)).done([this, alive, capturedSession, emitInvite](
				const MTPphone_ExportedGroupCallInvite &result) {
			if (!*alive || _session != capturedSession || !_session) return;
			result.match([&](const MTPDphone_exportedGroupCallInvite &data) {
				emitInvite(qs(data.vlink()), QString());
			});
		}).fail([this, alive, capturedSession, call, fallbackPeerInvite, emitInvite](
				const MTP::Error &error) {
			if (!*alive || _session != capturedSession || !_session) return;
			if (Core::App().calls().currentGroupCall() != call) {
				emitInvite(QString(), error.type());
				return;
			}
			const auto fb = fallbackPeerInvite();
			if (!fb.isEmpty()) {
				emitInvite(fb, QString());
				return;
			}
			if (call->canManage() && PeerInputValid(call->peer())) {
				_session->api().request(MTPmessages_ExportChatInvite(
					MTP_flags(0),
					call->peer()->input(),
					MTPint(),
					MTPint(),
					MTPstring(),
					MTPStarsSubscriptionPricing()
				)).done([this, alive, capturedSession, emitInvite](
						const MTPExportedChatInvite &res) {
					if (!*alive || _session != capturedSession || !_session) return;
					res.match([&](const MTPDchatInviteExported &d) {
						emitInvite(qs(d.vlink()), QString());
					}, [&](const MTPDchatInvitePublicJoinRequests &) {
						emitInvite(QString(), u"JOIN_REQUESTS_ONLY"_q);
					});
				}).fail([this, alive, capturedSession, emitInvite, origErr = error.type()](
						const MTP::Error &) {
					if (!*alive || _session != capturedSession || !_session) return;
					emitInvite(QString(), origErr);
				}).send();
			} else {
				emitInvite(QString(), error.type());
			}
		}).send();
	} else if (action == u"rejoin_as"_q && _session) {
		const auto pid = o.value(u"peerId"_q).toString().toULongLong();
		const auto emitErr = [this](const QString &msg) {
			QJsonObject res;
			res[u"ok"_q] = false;
			res[u"action"_q] = u"rejoin_as"_q;
			res[u"error"_q] = msg;
			PostJsonEvent("wave4_action_result", ToUtf8Json(res));
		};
		auto *targetPeer = pid
			? _session->data().peerLoaded(PeerId(pid))
			: nullptr;
		if (!targetPeer) {
			emitErr(u"Selected peer is not loaded"_q);
			return;
		}
		if (call->rtmp() || call->videoStream()) {
			emitErr(u"Cannot switch identity in this stream"_q);
			return;
		}
		if (!PeerInputValid(call->peer())) {
			emitErr(u"Invalid call peer"_q);
			return;
		}
		const auto alive = _aliveToken;
		auto *capturedSession = _session;
		const auto targetId = targetPeer->id;
		_session->api().request(MTPphone_GetGroupCallJoinAs(
			call->peer()->input()
		)).done([this, alive, capturedSession, call, targetId, emitErr](
				const MTPphone_JoinAsPeers &result) {
			if (!*alive
					|| _session != capturedSession
					|| !_session
					|| Core::App().calls().currentGroupCall() != call) {
				return;
			}
			std::vector<not_null<PeerData*>> list;
			result.match([&](const MTPDphone_joinAsPeers &data) {
				_session->data().processUsers(data.vusers());
				_session->data().processChats(data.vchats());
				const auto &peers = data.vpeers().v;
				list.reserve(peers.size());
				for (const auto &peer : peers) {
					const auto peerId = peerFromMTP(peer);
					if (const auto loaded = _session->data().peerLoaded(peerId)) {
						if (!ranges::contains(list, not_null{ loaded })) {
							list.push_back(loaded);
						}
					}
				}
			});
			const auto resolved = _session->data().peerLoaded(targetId);
			if (!resolved || !ranges::contains(list, not_null{ resolved })) {
				emitErr(u"Cannot join this voice chat as the selected peer"_q);
				return;
			}
			const auto st = call->state();
			if (!call->scheduleDate()
					&& st != Calls::GroupCall::State::Joining
					&& st != Calls::GroupCall::State::Joined
					&& st != Calls::GroupCall::State::Connecting) {
				return;
			}
			call->rejoinAs(Calls::Group::JoinInfo{
				.peer = call->peer(),
				.joinAs = not_null{ resolved },
				.possibleJoinAs = std::move(list),
			});
			EmitGroupCallState();
		}).fail([this, alive, capturedSession, emitErr](
				const MTP::Error &error) {
			if (!*alive || _session != capturedSession || !_session) {
				return;
			}
			emitErr(error.type());
		}).send();
	} else if (action == u"set_join_muted"_q && _session) {
		auto *real = call->lookupReal();
		const auto emitResult = [this](
				bool ok,
				bool joinMutedValue,
				const QString &err) {
			QJsonObject res;
			res[u"ok"_q] = ok;
			res[u"action"_q] = u"set_join_muted"_q;
			res[u"joinMuted"_q] = joinMutedValue;
			if (!err.isEmpty()) {
				res[u"error"_q] = err;
			}
			PostJsonEvent("wave4_action_result", ToUtf8Json(res));
		};
		const bool currentMuted = real ? real->joinMuted() : false;
		const auto peer = call->peer();
		if (!real
				|| call->conference()
				|| call->rtmp()
				|| peer->isUser()
				|| !peer->canManageGroupCall()
				|| !real->canChangeJoinMuted()) {
			emitResult(
				false,
				currentMuted,
				u"Cannot change mute-new setting for this call"_q);
			return;
		}
		const bool joinMuted = o.contains(u"joinMuted"_q)
			? o.value(u"joinMuted"_q).toBool(currentMuted)
			: o.value(u"enabled"_q).toBool(currentMuted);
		if (currentMuted == joinMuted) {
			emitResult(true, currentMuted, QString());
			EmitGroupCallState();
			return;
		}
		using Flag = MTPphone_ToggleGroupCallSettings::Flag;
		const auto alive = _aliveToken;
		auto *capturedSession = _session;
		const auto peerId = peer->id;
		const auto callId = real->id();
		const bool prevJoinMuted = currentMuted;
		real->setJoinMutedLocally(joinMuted);
		EmitGroupCallState();
		capturedSession->api().request(MTPphone_ToggleGroupCallSettings(
			MTP_flags(Flag::f_join_muted),
			real->input(),
			MTP_bool(joinMuted),
			MTPBool(), // messages_enabled
			MTPlong() // send_paid_messages_stars
		)).done([this, alive, capturedSession, peerId, callId, joinMuted, emitResult](
				const MTPUpdates &result) {
			if (!*alive || _session != capturedSession || !_session) {
				return;
			}
			capturedSession->api().applyUpdates(result);
			auto *p = capturedSession->data().peerLoaded(peerId);
			auto *realNow = p ? p->groupCall() : nullptr;
			const bool effective = (realNow && realNow->id() == callId)
				? realNow->joinMuted()
				: joinMuted;
			emitResult(true, effective, QString());
			EmitGroupCallState();
		}).fail([this, alive, capturedSession, peerId, callId, prevJoinMuted, emitResult](
				const MTP::Error &error) {
			if (!*alive || _session != capturedSession || !_session) {
				return;
			}
			auto *p = capturedSession->data().peerLoaded(peerId);
			auto *realNow = p ? p->groupCall() : nullptr;
			if (realNow && realNow->id() == callId) {
				realNow->setJoinMutedLocally(prevJoinMuted);
			}
			emitResult(false, prevJoinMuted, error.type());
			EmitGroupCallState();
		}).send();
	}
}

} // namespace FlutterBridge::detail
