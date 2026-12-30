#include "flutter_bridge/bridge_controller.h"
#include "flutter_bridge/settings/settings_internal.h"

#include "api/api_chat_links.h"
#include "api/api_global_privacy.h"
#include "api/api_peer_colors.h"
#include "api/api_ringtones.h"
#include "api/api_sensitive_content.h"
#include "api/api_user_names.h"
#include "chat_helpers/spellchecker_common.h"
#include "core/shortcuts.h"
#include "crl/crl_on_main.h"
#include "data/business/data_business_chatbots.h"
#include "data/business/data_business_common.h"
#include "data/business/data_business_info.h"
#include "data/business/data_shortcut_messages.h"
#include "data/components/passkeys.h"
#include "data/data_birthday.h"
#include "data/data_location.h"
#include "lang/lang_keys.h"
#include "mtproto/proxy_check.h"
#include "spellcheck/platform/platform_spellcheck.h"
#include "spellcheck/spellcheck_utils.h"
#include "storage/storage_account.h"
#include "ui/chat/chat_style.h"

#include <QtCore/QFile>
#include <QtCore/QFileInfo>
#include <QtCore/QMimeDatabase>
#include <QtGui/QKeySequence>

#include <cmath>
#include <cstring>

namespace FlutterBridge::detail {

void CoreBridgeController::AccountProfileAction(const std::string &jsonUtf8) {
	if (!_session) {
		return;
	}
	const auto doc = QJsonDocument::fromJson(
		QByteArray::fromStdString(jsonUtf8));
	if (!doc.isObject()) {
		return;
	}
	const auto o = doc.object();
	const auto action = o.value(u"action"_q).toString();
	const auto alive = _aliveToken;
	auto *capturedSession = _session;

	const auto parseId = [](const QJsonValue &v) -> uint64_t {
		if (v.isString()) {
			bool ok = false;
			const auto val = v.toString().trimmed().toULongLong(&ok);
			return ok ? val : 0ULL;
		}
		const auto n = v.toInteger(0);
		return n > 0 ? static_cast<uint64_t>(n) : 0ULL;
	};
	const auto emitActionResult = [](
			const QString &act,
			bool ok,
			const QString &error = QString()) {
		QJsonObject res;
		res[u"action"_q] = act;
		res[u"ok"_q] = ok;
		res[u"error"_q] = error;
		PostJsonEvent("account_profile_result", ToUtf8Json(res));
	};
	const auto refreshSelfProfile = [this] {
		if (!_session) {
			return;
		}
		const auto self = _session->user();
		self->updateFull();
		EmitSessionState();
		if (_profilePeerId == self->id) {
			PostJsonEvent("profile_info", ToUtf8Json(BuildPeerInfoObject(self)));
		}
		if (_activePeerId == self->id) {
			EmitPeerInfo();
		}
	};
	const auto resolveTargetPeer = [this, &parseId](const QJsonValue &v) -> PeerData* {
		const auto raw = parseId(v);
		return (raw == 0)
			? _session->user().get()
			: _session->data().peerLoaded(PeerId(raw));
	};
	const auto reloadUsernamesFor = [this, alive, capturedSession](
			not_null<PeerData*> peer) {
		_usernamesLifetime.destroy();
		const auto pidStr = QString::number(peer->id.value);
		_session->api().usernames().loadUsernames(
			peer
		) | rpl::on_next([this, alive, capturedSession, pidStr](
				const Data::Usernames &list) {
			if (!*alive || _session != capturedSession) {
				return;
			}
			QJsonArray arr;
			for (const auto &u : list) {
				QJsonObject uo;
				uo[u"username"_q] = u.username;
				uo[u"active"_q] = u.active;
				uo[u"editable"_q] = u.editable;
				arr.append(uo);
			}
			QJsonObject out;
			out[u"peerId"_q] = pidStr;
			out[u"usernames"_q] = arr;
			PostJsonEvent("usernames_list", ToUtf8Json(out));
		}, _usernamesLifetime);
	};

	if (action == u"send_change_phone_code"_q) {
		const auto phone = o.value(u"phone"_q).toString().trimmed();
		_session->api().request(MTPaccount_SendChangePhoneCode(
			MTP_string(phone),
			MTP_codeSettings(
				MTP_flags(0),
				MTPVector<MTPbytes>(),
				MTPstring(),
				MTPBool())
		)).done([this, alive, capturedSession, phone](
				const MTPauth_SentCode &result) {
			if (!*alive || _session != capturedSession) return;
			result.match([&](const MTPDauth_sentCode &data) {
				QJsonObject st;
				st[u"step"_q] = u"code_sent"_q;
				st[u"phone"_q] = phone;
				st[u"phoneCodeHash"_q] = QString::fromLatin1(
					qba(data.vphone_code_hash()));
				st[u"timeout"_q] = data.vtimeout() ? data.vtimeout()->v : 0;
				st[u"error"_q] = QString();
				PostJsonEvent("change_phone_state", ToUtf8Json(st));
			}, [&](const MTPDauth_sentCodeSuccess &) {
				QJsonObject st;
				st[u"step"_q] = u"done"_q;
				st[u"phone"_q] = phone;
				st[u"error"_q] = QString();
				PostJsonEvent("change_phone_state", ToUtf8Json(st));
			}, [&](const MTPDauth_sentCodePaymentRequired &) {
				QJsonObject st;
				st[u"step"_q] = u"error"_q;
				st[u"phone"_q] = phone;
				st[u"error"_q] = u"PAYMENT_REQUIRED"_q;
				PostJsonEvent("change_phone_state", ToUtf8Json(st));
			});
		}).fail([this, alive, capturedSession, phone](const MTP::Error &error) {
			if (!*alive || _session != capturedSession) return;
			QJsonObject st;
			st[u"step"_q] = u"error"_q;
			st[u"phone"_q] = phone;
			st[u"error"_q] = error.type();
			PostJsonEvent("change_phone_state", ToUtf8Json(st));
		}).send();
	} else if (action == u"confirm_change_phone"_q) {
		const auto phone = o.value(u"phone"_q).toString().trimmed();
		const auto hash = o.value(u"phoneCodeHash"_q).toString().trimmed();
		const auto code = o.value(u"code"_q).toString().trimmed();
		_session->api().request(MTPaccount_ChangePhone(
			MTP_string(phone),
			MTP_string(hash),
			MTP_string(code)
		)).done([this, alive, capturedSession, phone, refreshSelfProfile](
				const MTPUser &user) {
			if (!*alive || _session != capturedSession || !_session) return;
			_session->data().processUser(user);
			QJsonObject st;
			st[u"step"_q] = u"done"_q;
			st[u"phone"_q] = phone;
			st[u"error"_q] = QString();
			PostJsonEvent("change_phone_state", ToUtf8Json(st));
			refreshSelfProfile();
		}).fail([this, alive, capturedSession, phone](const MTP::Error &error) {
			if (!*alive || _session != capturedSession) return;
			QJsonObject st;
			st[u"step"_q] = u"error"_q;
			st[u"phone"_q] = phone;
			st[u"error"_q] = error.type();
			PostJsonEvent("change_phone_state", ToUtf8Json(st));
		}).send();
	} else if (action == u"load_usernames"_q) {
		auto *peer = resolveTargetPeer(o.value(u"peerId"_q));
		if (!peer) {
			QJsonObject out;
			out[u"peerId"_q] = u"0"_q;
			out[u"usernames"_q] = QJsonArray();
			PostJsonEvent("usernames_list", ToUtf8Json(out));
			return;
		}
		reloadUsernamesFor(peer);
	} else if (action == u"toggle_username"_q) {
		auto *peer = resolveTargetPeer(o.value(u"peerId"_q));
		const auto username = o.value(u"username"_q).toString().trimmed();
		const bool active = o.value(u"active"_q).toBool(true);
		if (!peer || username.isEmpty()) {
			emitActionResult(action, false, u"INVALID_ARGUMENT"_q);
			return;
		}
		const auto onDone = [this, alive, capturedSession, action, peer, emitActionResult, reloadUsernamesFor](
				const MTPBool &) {
			if (!*alive || _session != capturedSession || !_session) return;
			emitActionResult(action, true);
			reloadUsernamesFor(peer);
		};
		const auto onFail = [this, alive, capturedSession, action, emitActionResult](
				const MTP::Error &error) {
			if (!*alive || _session != capturedSession) return;
			emitActionResult(action, false, error.type());
		};
		if (peer->isSelf()) {
			_session->api().request(MTPaccount_ToggleUsername(
				MTP_string(username),
				MTP_bool(active)
			)).done(onDone).fail(onFail).send();
		} else if (auto *ch = peer->asChannel()) {
			if (!PeerInputValid(ch)) {
				emitActionResult(action, false, u"INVALID_PEER_INPUT"_q);
			} else {
				_session->api().request(MTPchannels_ToggleUsername(
					ch->inputChannel(),
					MTP_string(username),
					MTP_bool(active)
				)).done(onDone).fail(onFail).send();
			}
		} else {
			emitActionResult(action, false, u"UNSUPPORTED_PEER"_q);
		}
	} else if (action == u"reorder_usernames"_q) {
		auto *peer = resolveTargetPeer(o.value(u"peerId"_q));
		const auto orderArr = o.value(u"order"_q).toArray();
		QVector<MTPstring> tlOrder;
		tlOrder.reserve(orderArr.size());
		for (const auto &v : orderArr) {
			const auto s = v.toString().trimmed();
			if (!s.isEmpty()) {
				tlOrder.push_back(MTP_string(s));
			}
		}
		if (!peer || tlOrder.isEmpty()) {
			emitActionResult(action, false, u"INVALID_ARGUMENT"_q);
			return;
		}
		const auto onDone = [this, alive, capturedSession, action, peer, emitActionResult, reloadUsernamesFor](
				const MTPBool &) {
			if (!*alive || _session != capturedSession || !_session) return;
			emitActionResult(action, true);
			reloadUsernamesFor(peer);
		};
		const auto onFail = [this, alive, capturedSession, action, emitActionResult](
				const MTP::Error &error) {
			if (!*alive || _session != capturedSession) return;
			emitActionResult(action, false, error.type());
		};
		if (peer->isSelf()) {
			_session->api().request(MTPaccount_ReorderUsernames(
				MTP_vector<MTPstring>(std::move(tlOrder))
			)).done(onDone).fail(onFail).send();
		} else if (auto *ch = peer->asChannel()) {
			if (!PeerInputValid(ch)) {
				emitActionResult(action, false, u"INVALID_PEER_INPUT"_q);
			} else {
				_session->api().request(MTPchannels_ReorderUsernames(
					ch->inputChannel(),
					MTP_vector<MTPstring>(std::move(tlOrder))
				)).done(onDone).fail(onFail).send();
			}
		} else {
			emitActionResult(action, false, u"UNSUPPORTED_PEER"_q);
		}
	} else if (action == u"update_personal_channel"_q) {
		const auto rawChId = parseId(o.value(u"channelId"_q));
		ChannelData *ch = nullptr;
		if (rawChId != 0) {
			auto *p = _session->data().peerLoaded(PeerId(rawChId));
			if (!p || !p->asChannel()) {
				p = _session->data().peerLoaded(
					peerFromChannel(ChannelId(rawChId)));
			}
			ch = p ? p->asChannel() : nullptr;
			if (!ch || !PeerInputValid(ch)) {
				emitActionResult(
					action,
					false,
					ch ? u"INVALID_PEER_INPUT"_q : u"CHANNEL_NOT_FOUND"_q);
				return;
			}
		}
		const auto self = _session->user();
		const auto chId = ch ? peerToChannel(ch->id) : ChannelId();
		MsgId msgId;
		if (ch) {
			if (const auto *h = _session->data().historyLoaded(ch->id)) {
				if (const auto *last = h->lastServerMessage()) {
					msgId = last->id;
				}
			}
		}
		_session->api().request(MTPaccount_UpdatePersonalChannel(
			ch ? ch->inputChannel() : MTP_inputChannelEmpty()
		)).done([this, alive, capturedSession, action, self, chId, msgId, emitActionResult, refreshSelfProfile](
				const MTPBool &) {
			if (!*alive || _session != capturedSession || !_session) return;
			self->setPersonalChannel(chId, msgId);
			emitActionResult(action, true);
			refreshSelfProfile();
		}).fail([this, alive, capturedSession, action, emitActionResult](
				const MTP::Error &error) {
			if (!*alive || _session != capturedSession) return;
			emitActionResult(action, false, error.type());
		}).send();
	} else if (action == u"update_birthday"_q) {
		const bool clear = o.value(u"clear"_q).toBool(false);
		const int day = o.value(u"day"_q).toInt(0);
		const int month = o.value(u"month"_q).toInt(0);
		const int year = o.value(u"year"_q).toInt(0);
		const Data::Birthday bday = clear
			? Data::Birthday()
			: Data::Birthday(day, month, year);
		if (!clear && !bday.valid()) {
			emitActionResult(action, false, u"BIRTHDAY_INVALID"_q);
			return;
		}
		using Flag = MTPaccount_UpdateBirthday::Flag;
		using BFlag = MTPDbirthday::Flag;
		const auto self = _session->user();
		_session->api().request(MTPaccount_UpdateBirthday(
			MTP_flags(bday ? Flag::f_birthday : Flag()),
			MTP_birthday(
				MTP_flags(bday.year() ? BFlag::f_year : BFlag()),
				MTP_int(bday.day()),
				MTP_int(bday.month()),
				MTP_int(bday.year()))
		)).done([this, alive, capturedSession, action, self, bday, emitActionResult, refreshSelfProfile](
				const MTPBool &) {
			if (!*alive || _session != capturedSession || !_session) return;
			self->setBirthday(bday);
			emitActionResult(action, true);
			refreshSelfProfile();
		}).fail([this, alive, capturedSession, action, emitActionResult](
				const MTP::Error &error) {
			if (!*alive || _session != capturedSession) return;
			emitActionResult(action, false, error.type());
		}).send();
	} else if (action == u"set_emoji_status"_q) {
		const auto docId = static_cast<DocumentId>(parseId(o.value(u"docId"_q)));
		const TimeId until = static_cast<TimeId>(o.value(u"until"_q).toInt(0));
		using EFlag = MTPDemojiStatus::Flag;
		const auto status = (docId == 0)
			? MTP_emojiStatusEmpty()
			: MTP_emojiStatus(
				MTP_flags(until ? EFlag::f_until : EFlag()),
				MTP_long(docId),
				MTP_int(until));
		const auto self = _session->user();
		_session->api().request(MTPaccount_UpdateEmojiStatus(
			status
		)).done([this, alive, capturedSession, action, self, docId, until, emitActionResult, refreshSelfProfile](
				const MTPBool &) {
			if (!*alive || _session != capturedSession || !_session) return;
			self->setEmojiStatus(
				docId ? EmojiStatusId{ .documentId = docId } : EmojiStatusId(),
				until);
			emitActionResult(action, true);
			refreshSelfProfile();
		}).fail([this, alive, capturedSession, action, emitActionResult](
				const MTP::Error &error) {
			if (!*alive || _session != capturedSession) return;
			emitActionResult(action, false, error.type());
		}).send();
	} else if (action == u"load_peer_colors"_q) {
		const auto emitPalette = [this] {
			if (!_session) return;
			const auto &pc = _session->api().peerColors();
			const auto indices = pc.indicesCurrent();
			const auto &reqGroup = pc.requiredLevelsGroup();
			const auto &reqChannel = pc.requiredLevelsChannel();
			std::unordered_set<uint8> suggestedSet;
			for (const auto s : pc.suggested()) {
				suggestedSet.insert(s);
			}
			QJsonArray colorsArr;
			if (indices.colors) {
				const auto &arr = *indices.colors;
				for (int i = 0; i < static_cast<int>(arr.size()); ++i) {
					const auto &data = arr[i];
					QJsonArray lightArr;
					QJsonArray darkArr;
					for (const auto c : data.light) {
						if (c != 0) lightArr.append(static_cast<qint64>(c & 0x00FFFFFF));
					}
					for (const auto c : data.dark) {
						if (c != 0) darkArr.append(static_cast<qint64>(c & 0x00FFFFFF));
					}
					if (lightArr.isEmpty() && darkArr.isEmpty()) {
						continue;
					}
					QJsonObject co;
					co[u"index"_q] = i;
					co[u"palette"_q] = lightArr;
					co[u"darkPalette"_q] = darkArr;
					co[u"suggested"_q] = suggestedSet.contains(static_cast<uint8>(i));
					const auto cg = reqGroup.find(static_cast<uint8>(i));
					const auto cc = reqChannel.find(static_cast<uint8>(i));
					co[u"groupMinLevel"_q] = (cg != end(reqGroup)) ? cg->second : 0;
					co[u"channelMinLevel"_q] = (cc != end(reqChannel)) ? cc->second : 0;
					colorsArr.append(co);
				}
			}
			QJsonArray profileArr;
			for (const auto idx : pc.profileColorIndices()) {
				const auto prof = pc.colorProfileFor(idx);
				if (!prof) {
					continue;
				}
				const auto toInts = [](const std::vector<QColor> &vec) {
					QJsonArray a;
					for (const auto &c : vec) {
						a.append(static_cast<qint64>(c.rgb() & 0x00FFFFFF));
					}
					return a;
				};
				QJsonObject po;
				po[u"index"_q] = static_cast<int>(idx);
				po[u"palette"_q] = toInts(prof->palette);
				po[u"bg"_q] = toInts(prof->bg);
				po[u"story"_q] = toInts(prof->story);
				po[u"channelMinLevel"_q] = pc.requiredLevelFor(
					PeerId(), idx, false, true);
				po[u"groupMinLevel"_q] = pc.requiredLevelFor(
					PeerId(), idx, true, true);
				profileArr.append(po);
			}
			const auto self = _session->user();
			QJsonObject out;
			out[u"colors"_q] = colorsArr;
			out[u"profileColors"_q] = profileArr;
			out[u"selfAccentIndex"_q] = static_cast<int>(self->colorIndex());
			out[u"selfBackgroundEmojiId"_q] = QString::number(
				static_cast<qulonglong>(self->backgroundEmojiId()));
			out[u"selfProfileColorIndex"_q] = self->colorProfileIndex().has_value()
				? static_cast<int>(*self->colorProfileIndex())
				: -1;
			out[u"selfProfileBackgroundEmojiId"_q] = QString::number(
				static_cast<qulonglong>(self->profileBackgroundEmojiId()));
			PostJsonEvent("peer_colors_palette", ToUtf8Json(out));
		};
		emitPalette();
		if (!_session->api().peerColors().indicesCurrent().colors) {
			_peerColorsLifetime.destroy();
			_session->api().peerColors().indicesValue(
			) | rpl::skip(1) | rpl::take(1) | rpl::on_next([
					this, alive, capturedSession, emitPalette](
					const Ui::ColorIndicesCompressed &) {
				if (!*alive || _session != capturedSession) return;
				emitPalette();
			}, _peerColorsLifetime);
		}
	} else if (action == u"update_peer_color"_q) {
		const bool forProfile = o.value(u"forProfile"_q).toBool(false);
		const int colorIndex = o.value(u"colorIndex"_q).toInt(-1);
		const auto bgEmojiId = static_cast<DocumentId>(
			parseId(o.value(u"backgroundEmojiId"_q)));
		using Flag = MTPaccount_UpdateColor::Flag;
		using ColorFlag = MTPDpeerColor::Flag;
		const bool hasColor = (colorIndex >= 0);
		const auto colorFlags = ColorFlag()
			| (hasColor ? ColorFlag::f_color : ColorFlag(0))
			| (bgEmojiId ? ColorFlag::f_background_emoji_id : ColorFlag(0));
		const auto flags = (forProfile ? Flag::f_for_profile : Flag(0))
			| ((hasColor || bgEmojiId) ? Flag::f_color : Flag(0));
		const auto self = _session->user();
		_session->api().request(MTPaccount_UpdateColor(
			MTP_flags(flags),
			MTP_peerColor(
				MTP_flags(colorFlags),
				MTP_int(std::max(0, colorIndex)),
				MTP_long(bgEmojiId))
		)).done([this, alive, capturedSession, action, self, forProfile, colorIndex, bgEmojiId, emitActionResult, refreshSelfProfile](
				const MTPBool &) {
			if (!*alive || _session != capturedSession || !_session) return;
			if (forProfile) {
				if (colorIndex < 0) {
					self->clearColorProfileIndex();
				} else {
					self->changeColorProfileIndex(static_cast<uint8>(colorIndex));
				}
				self->changeProfileBackgroundEmojiId(bgEmojiId);
			} else {
				if (colorIndex < 0) {
					self->clearColorIndex();
				} else {
					self->changeColorIndex(static_cast<uint8>(colorIndex));
				}
				self->changeBackgroundEmojiId(bgEmojiId);
			}
			emitActionResult(action, true);
			refreshSelfProfile();
		}).fail([this, alive, capturedSession, action, emitActionResult](
				const MTP::Error &error) {
			if (!*alive || _session != capturedSession) return;
			emitActionResult(action, false, error.type());
		}).send();
	}
}

void CoreBridgeController::PeerNotifyAction(const std::string &jsonUtf8) {
	if (!_session) {
		return;
	}
	const auto doc = QJsonDocument::fromJson(
		QByteArray::fromStdString(jsonUtf8));
	if (!doc.isObject()) {
		return;
	}
	const auto o = doc.object();
	const auto action = o.value(u"action"_q).toString();
	const auto peerRaw = o.value(u"peerId"_q).isString()
		? o.value(u"peerId"_q).toString().trimmed().toULongLong()
		: static_cast<uint64_t>(std::max<qint64>(0, o.value(u"peerId"_q).toInteger(0)));
	const auto emitNotifyResult = [](
			uint64_t pid,
			bool ok,
			qint64 muteUntil,
			bool silentPosts,
			DocumentId soundId,
			const QString &error = QString()) {
		QJsonObject out;
		out[u"peerId"_q] = QString::number(static_cast<qulonglong>(pid));
		out[u"ok"_q] = ok;
		out[u"muteUntil"_q] = muteUntil;
		out[u"silentPosts"_q] = silentPosts;
		out[u"soundId"_q] = QString::number(static_cast<qulonglong>(soundId));
		out[u"error"_q] = error;
		PostJsonEvent("peer_notify_result", ToUtf8Json(out));
	};
	auto *peer = peerRaw
		? _session->data().peerLoaded(PeerId(peerRaw))
		: nullptr;
	if (!peer) {
		emitNotifyResult(peerRaw, false, 0, false, 0, u"PEER_NOT_FOUND"_q);
		return;
	}

	auto &ns = _session->data().notifySettings();
	if (action == u"set_mute"_q) {
		const auto mode = o.value(u"mode"_q).toString(u"unmute"_q);
		const int seconds = std::max(0, o.value(u"seconds"_q).toInt(0));
		Data::MuteValue mute;
		if (mode == u"forever"_q) {
			mute.forever = true;
		} else if (mode == u"duration"_q && seconds > 0) {
			mute.period = seconds;
		} else {
			mute.unmute = true;
		}
		const std::optional<bool> silentPosts = o.contains(u"silent"_q)
			? std::make_optional(o.value(u"silent"_q).toBool(false))
			: std::nullopt;
		ns.update(peer, mute, silentPosts, std::nullopt, std::nullopt);
	} else if (action == u"set_sound"_q) {
		const auto soundType = o.value(u"soundType"_q).toString(u"default"_q);
		Data::NotifySound sound;
		if (soundType == u"none"_q) {
			sound.none = true;
		} else if (soundType == u"ringtone"_q) {
			const auto rid = o.value(u"ringtoneId"_q).isString()
				? o.value(u"ringtoneId"_q).toString().trimmed().toULongLong()
				: static_cast<uint64_t>(std::max<qint64>(
					0, o.value(u"ringtoneId"_q).toInteger(0)));
			if (rid == 0) {
				emitNotifyResult(
					peer->id.value,
					false,
					static_cast<qint64>(peer->notify().muteUntil().value_or(0)),
					peer->notify().silentPosts().value_or(false),
					peer->notify().sound() ? peer->notify().sound()->id : 0,
					u"INVALID_RINGTONE"_q);
				return;
			}
			sound.id = static_cast<DocumentId>(rid);
		}
		ns.update(peer, {}, std::nullopt, sound, std::nullopt);
	} else {
		emitNotifyResult(
			peer->id.value,
			false,
			static_cast<qint64>(peer->notify().muteUntil().value_or(0)),
			peer->notify().silentPosts().value_or(false),
			peer->notify().sound() ? peer->notify().sound()->id : 0,
			u"UNKNOWN_ACTION"_q);
		return;
	}

	emitNotifyResult(
		peer->id.value,
		true,
		static_cast<qint64>(peer->notify().muteUntil().value_or(0)),
		peer->notify().silentPosts().value_or(false),
		peer->notify().sound() ? peer->notify().sound()->id : 0);
	if (_activePeerId == peer->id) {
		EmitPeerInfo();
	}
	if (_profilePeerId == peer->id) {
		PostJsonEvent("profile_info", ToUtf8Json(BuildPeerInfoObject(peer)));
	}
	ScheduleDialogsEmit();
}

void CoreBridgeController::RingtonesAction(const std::string &jsonUtf8) {
	if (!_session) {
		return;
	}
	const auto doc = QJsonDocument::fromJson(
		QByteArray::fromStdString(jsonUtf8));
	if (!doc.isObject()) {
		return;
	}
	const auto o = doc.object();
	const auto action = o.value(u"action"_q).toString();
	const auto alive = _aliveToken;
	auto *capturedSession = _session;

	const auto loadRingtones = [this, alive, capturedSession] {
		if (!*alive || _session != capturedSession || !_session) {
			return;
		}
		_session->api().request(MTPaccount_GetSavedRingtones(
			MTP_long(0)
		)).done([this, alive, capturedSession](
				const MTPaccount_SavedRingtones &result) {
			if (!*alive || _session != capturedSession || !_session) return;
			QJsonArray arr;
			result.match([&](const MTPDaccount_savedRingtones &data) {
				for (const auto &d : data.vringtones().v) {
					const auto docPtr = _session->data().processDocument(d);
					docPtr->forceToCache(true);
					RegisterDoc(docPtr);
					QJsonObject r;
					r[u"docId"_q] = QString::number(
						static_cast<qulonglong>(docPtr->id));
					QString title;
					if (const auto *song = docPtr->song();
							song && !song->title.isEmpty()) {
						title = song->performer.isEmpty()
							? song->title
							: (song->performer + u" - "_q + song->title);
					} else {
						title = docPtr->filename();
					}
					r[u"title"_q] = title.isEmpty() ? u"Ringtone"_q : title;
					r[u"size"_q] = static_cast<qint64>(docPtr->size);
					r[u"durationMs"_q] = static_cast<qint64>(docPtr->duration());
					r[u"mimeType"_q] = docPtr->mimeString();
					arr.append(r);
				}
			}, [&](const MTPDaccount_savedRingtonesNotModified &) {
			});
			QJsonObject out;
			out[u"ringtones"_q] = arr;
			out[u"ok"_q] = true;
			out[u"error"_q] = QString();
			PostJsonEvent("saved_ringtones", ToUtf8Json(out));
		}).fail([this, alive, capturedSession](const MTP::Error &error) {
			if (!*alive || _session != capturedSession) return;
			QJsonObject out;
			out[u"ringtones"_q] = QJsonArray();
			out[u"ok"_q] = false;
			out[u"error"_q] = error.type();
			PostJsonEvent("saved_ringtones", ToUtf8Json(out));
		}).send();
	};

	if (action == u"load"_q) {
		loadRingtones();
	} else if (action == u"remove"_q) {
		const auto docId = static_cast<DocumentId>(
			o.value(u"docId"_q).isString()
				? o.value(u"docId"_q).toString().trimmed().toULongLong()
				: static_cast<uint64_t>(std::max<qint64>(
					0, o.value(u"docId"_q).toInteger(0))));
		if (docId == 0) {
			QJsonObject out;
			out[u"ringtones"_q] = QJsonArray();
			out[u"ok"_q] = false;
			out[u"error"_q] = u"INVALID_DOC_ID"_q;
			PostJsonEvent("saved_ringtones", ToUtf8Json(out));
			return;
		}
		const auto docIt = _docById.find(docId);
		const auto inputDoc = (docIt != _docById.end()
				&& !docIt->second->isNull())
			? docIt->second->mtpInput()
			: MTP_inputDocumentEmpty();
		if (inputDoc.type() == mtpc_inputDocumentEmpty) {
			QJsonObject out;
			out[u"ringtones"_q] = QJsonArray();
			out[u"ok"_q] = false;
			out[u"error"_q] = u"RINGTONE_NOT_LOADED"_q;
			PostJsonEvent("saved_ringtones", ToUtf8Json(out));
			return;
		}
		_session->api().request(MTPaccount_SaveRingtone(
			inputDoc,
			MTP_bool(true)
		)).done([this, alive, capturedSession, loadRingtones](
				const MTPaccount_SavedRingtone &) {
			if (!*alive || _session != capturedSession) return;
			loadRingtones();
		}).fail([this, alive, capturedSession](const MTP::Error &error) {
			if (!*alive || _session != capturedSession) return;
			QJsonObject out;
			out[u"ringtones"_q] = QJsonArray();
			out[u"ok"_q] = false;
			out[u"error"_q] = error.type();
			PostJsonEvent("saved_ringtones", ToUtf8Json(out));
		}).send();
	} else if (action == u"upload"_q) {
		const auto path = o.value(u"path"_q).toString().trimmed();
		QFile f(path);
		if (path.isEmpty() || !f.open(QIODevice::ReadOnly)) {
			QJsonObject out;
			out[u"ringtones"_q] = QJsonArray();
			out[u"ok"_q] = false;
			out[u"error"_q] = u"FILE_OPEN_FAILED"_q;
			PostJsonEvent("saved_ringtones", ToUtf8Json(out));
			return;
		}
		const QByteArray bytes = f.readAll();
		if (bytes.isEmpty()
				|| bytes.size() > _session->api().ringtones().maxSize()) {
			QJsonObject out;
			out[u"ringtones"_q] = QJsonArray();
			out[u"ok"_q] = false;
			out[u"error"_q] = bytes.isEmpty()
				? u"FILE_EMPTY"_q
				: u"RINGTONE_TOO_LARGE"_q;
			PostJsonEvent("saved_ringtones", ToUtf8Json(out));
			return;
		}
		const QFileInfo fi(path);
		const QString filename = fi.fileName().isEmpty()
			? u"ringtone.mp3"_q
			: fi.fileName();
		const QString mime = QMimeDatabase().mimeTypeForFile(fi).name();
		_ringtonesLifetime.destroy();
		_session->api().ringtones().uploadDones(
		) | rpl::take(1) | rpl::on_next([
				this, alive, capturedSession, loadRingtones](DocumentId) {
			if (!*alive || _session != capturedSession) return;
			loadRingtones();
		}, _ringtonesLifetime);
		_session->api().ringtones().uploadFails(
		) | rpl::take(1) | rpl::on_next([
				this, alive, capturedSession](const QString &err) {
			if (!*alive || _session != capturedSession) return;
			QJsonObject out;
			out[u"ringtones"_q] = QJsonArray();
			out[u"ok"_q] = false;
			out[u"error"_q] = err;
			PostJsonEvent("saved_ringtones", ToUtf8Json(out));
		}, _ringtonesLifetime);
		_session->api().ringtones().upload(
			filename,
			mime.isEmpty() ? u"audio/mpeg"_q : mime,
			bytes);
	}
}

void CoreBridgeController::SessionSettingsAction(const std::string &jsonUtf8) {
	if (!_session) {
		return;
	}
	const auto doc = QJsonDocument::fromJson(
		QByteArray::fromStdString(jsonUtf8));
	if (!doc.isObject()) {
		return;
	}
	const auto o = doc.object();
	const auto action = o.value(u"action"_q).toString();
	if (action != u"change"_q) {
		return;
	}
	const auto parseSessionHash = [](const QJsonValue &v)
			-> std::optional<uint64_t> {
		if (v.isString()) {
			const auto s = v.toString().trimmed();
			if (s.isEmpty() || s.startsWith(u'+')) {
				return std::nullopt;
			}
			bool ok = false;
			if (s.startsWith(u'-')) {
				// MTProto authorization hashes are signed 64-bit integers.
				const auto n = s.toLongLong(&ok, 10);
				return ok
					? std::optional<uint64_t>(static_cast<uint64_t>(n))
					: std::nullopt;
			}
			const auto n = s.toULongLong(&ok, 10);
			return ok
				? std::optional<uint64_t>(static_cast<uint64_t>(n))
				: std::nullopt;
		}
		if (v.isDouble()) {
			const double d = v.toDouble();
			constexpr double kMaxExact = 9007199254740991.0; // 2^53 - 1
			if (!std::isfinite(d)
					|| std::floor(d) != d
					|| d < -kMaxExact
					|| d > kMaxExact) {
				return std::nullopt;
			}
			return static_cast<uint64_t>(static_cast<int64_t>(d));
		}
		return std::nullopt;
	};
	const auto parsedHash = parseSessionHash(o.value(u"hash"_q));
	if (!parsedHash) {
		QJsonObject res;
		res[u"ok"_q] = false;
		res[u"error"_q] = u"INVALID_SESSION_HASH"_q;
		PostJsonEvent("session_settings_result", ToUtf8Json(res));
		return;
	}
	const uint64_t hash = *parsedHash;
	const bool hasCalls = o.contains(u"callsDisabled"_q);
	const bool hasEncrypted = o.contains(u"encryptedDisabled"_q);
	const bool callsDisabled = o.value(u"callsDisabled"_q).toBool(false);
	const bool encryptedDisabled = o.value(u"encryptedDisabled"_q).toBool(false);
	if (!hasCalls && !hasEncrypted) {
		return;
	}
	using Flag = MTPaccount_ChangeAuthorizationSettings::Flag;
	const auto flags = (hasCalls ? Flag::f_call_requests_disabled : Flag(0))
		| (hasEncrypted ? Flag::f_encrypted_requests_disabled : Flag(0));
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	_session->api().request(MTPaccount_ChangeAuthorizationSettings(
		MTP_flags(flags),
		MTP_long(hash),
		hasEncrypted ? MTP_bool(encryptedDisabled) : MTPBool(),
		hasCalls ? MTP_bool(callsDisabled) : MTPBool()
	)).done([this, alive, capturedSession, hash, hasCalls, hasEncrypted, callsDisabled, encryptedDisabled](
			const MTPBool &) {
		if (!*alive || _session != capturedSession || !_session) return;
		auto &entry = _sessionRequestFlags[hash];
		if (hasCalls) entry.first = callsDisabled;
		if (hasEncrypted) entry.second = encryptedDisabled;
		EmitSessionsList(_session->api().authorizations().list());
		_session->api().authorizations().reload();
		QJsonObject res;
		res[u"ok"_q] = true;
		res[u"hash"_q] = QString::number(static_cast<qulonglong>(hash));
		PostJsonEvent("session_settings_result", ToUtf8Json(res));
	}).fail([this, alive, capturedSession, hash](const MTP::Error &error) {
		if (!*alive || _session != capturedSession) return;
		QJsonObject res;
		res[u"ok"_q] = false;
		res[u"hash"_q] = QString::number(static_cast<qulonglong>(hash));
		res[u"error"_q] = error.type();
		PostJsonEvent("session_settings_result", ToUtf8Json(res));
	}).send();
}

} // namespace FlutterBridge::detail
