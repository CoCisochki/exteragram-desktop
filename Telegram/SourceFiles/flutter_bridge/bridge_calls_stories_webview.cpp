#include "flutter_bridge/bridge_controller.h"

namespace FlutterBridge::detail {

void CoreBridgeController::StartCall(int64_t peerIdRaw, bool video) {
	if (!_session || peerIdRaw == 0) {
		return;
	}
	auto *peer = _session->data().peerLoaded(
		PeerId(static_cast<uint64>(peerIdRaw)));
	if (!peer) {
		return;
	}
	if (auto *user = peer->asUser()) {
		if (user->callsStatus() == UserData::CallsStatus::Private) {
			QJsonObject err;
			err[u"ok"_q] = false;
			err[u"action"_q] = u"start_call"_q;
			err[u"error"_q] = u"This user restricts incoming calls"_q;
			PostJsonEvent("wave4_action_result", ToUtf8Json(err));
			return;
		}
		Core::App().calls().startOutgoingCall(user, {
			.video = video,
			.isConfirmed = true,
		});
	}
}

void CoreBridgeController::CallAction(const std::string &actionUtf8) {
	auto *call = Core::App().calls().currentCall();
	if (!call) {
		QJsonObject off;
		off[u"active"_q] = false;
		PostJsonEvent("call_state", ToUtf8Json(off));
		return;
	}
	if (actionUtf8 == "answer") {
		call->answer();
	} else if (actionUtf8 == "hangup") {
		call->hangup();
	} else if (actionUtf8 == "mute") {
		call->setMuted(true);
	} else if (actionUtf8 == "unmute") {
		call->setMuted(false);
	} else if (actionUtf8 == "toggle_mute") {
		call->setMuted(!call->muted());
	}
}

void CoreBridgeController::BindActiveCall(Calls::Call *call) {
	_callLifetime.destroy();
	if (!call) {
		QJsonObject off;
		off[u"active"_q] = false;
		PostJsonEvent("call_state", ToUtf8Json(off));
		return;
	}
	rpl::combine(
		call->stateValue(),
		call->mutedValue(),
		call->remoteVideoStateValue()
	) | rpl::on_next([this, call](
			Calls::Call::State st,
			bool muted,
			Webrtc::VideoState) {
		EmitCallState(call, st, muted);
	}, _callLifetime);
}

void CoreBridgeController::EmitCallState(
		not_null<Calls::Call*> call,
		Calls::Call::State st,
		bool muted) {
	const auto user = call->user();
	const bool isEnded = (st == Calls::Call::State::Ended
		|| st == Calls::Call::State::EndedByOtherDevice
		|| st == Calls::Call::State::Failed
		|| st == Calls::Call::State::FailedHangingUp);
	QString stateStr = u"connecting"_q;
	switch (st) {
	case Calls::Call::State::Starting:
	case Calls::Call::State::WaitingInit:
	case Calls::Call::State::WaitingInitAck:
	case Calls::Call::State::Requesting:
		stateStr = u"calling"_q;
		break;
	case Calls::Call::State::Waiting:
	case Calls::Call::State::WaitingIncoming:
		stateStr = u"incoming"_q;
		break;
	case Calls::Call::State::Ringing:
		stateStr = u"ringing"_q;
		break;
	case Calls::Call::State::ExchangingKeys:
		stateStr = u"exchanging_keys"_q;
		break;
	case Calls::Call::State::Established:
		stateStr = u"active"_q;
		break;
	case Calls::Call::State::Busy:
		stateStr = u"busy"_q;
		break;
	case Calls::Call::State::HangingUp:
	case Calls::Call::State::MigrationHangingUp:
		stateStr = u"ending"_q;
		break;
	default:
		stateStr = isEnded ? u"ended"_q : u"connecting"_q;
		break;
	}
	QJsonObject out;
	out[u"active"_q] = !isEnded;
	out[u"peerId"_q] = QString::number(user->id.value);
	out[u"peerName"_q] = user->name();
	out[u"colorIndex"_q] = static_cast<int>(user->colorIndex());
	out[u"initials"_q] = PeerInitials(user->name());
	out[u"state"_q] = stateStr;
	out[u"muted"_q] = muted;
	out[u"isIncoming"_q] = (call->type() == Calls::Call::Type::Incoming);
	out[u"isVideo"_q] = call->isSharingVideo()
		|| call->remoteVideoState() != Webrtc::VideoState::Inactive;
	out[u"cameraSharing"_q] = call->isSharingCamera();
	out[u"remoteVideoActive"_q] =
		(call->remoteVideoState() == Webrtc::VideoState::Active);
	out[u"playbackVolume"_q] = call->playbackVolume();
	out[u"durationMs"_q] = static_cast<qint64>(call->getDurationMs());
	PostJsonEvent("call_state", ToUtf8Json(out));
}

} // namespace FlutterBridge::detail


namespace FlutterBridge {

using detail::TryController;

void DispatchStartCall(int64_t peerIdRaw, bool video) {
	DispatchOnQtMain([peerIdRaw, video] {
		if (auto *c = TryController()) {
			c->StartCall(peerIdRaw, video);
		}
	});
}

void DispatchCallAction(std::string actionUtf8) {
	DispatchOnQtMain([actionUtf8 = std::move(actionUtf8)] {
		if (auto *c = TryController()) {
			c->CallAction(actionUtf8);
		}
	});
}

} // namespace FlutterBridge
