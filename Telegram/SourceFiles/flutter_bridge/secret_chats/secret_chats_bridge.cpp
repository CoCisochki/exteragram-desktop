#include "flutter_bridge/secret_chats/secret_chats_bridge.h"

#include "apiwrap.h"
#include "base/timer.h"
#include "base/unixtime.h"
#include "core/utils.h"
#include "data/data_session.h"
#include "data/data_user.h"
#include "flutter_bridge/ayu_store.h"
#include "flutter_bridge/flutter_bridge_internal.h"
#include "flutter_bridge/secret_chats/secret_chats_internal.h"
#include "flutter_bridge/secret_chats/secret_crypto.h"
#include "main/main_session.h"
#include "mtproto/facade.h"
#include "mtproto/type_utils.h"

#include <QtCore/QJsonArray>
#include <QtCore/QJsonDocument>
#include <QtCore/QJsonObject>

#include <openssl/crypto.h>
#include <algorithm>
#include <functional>
#include <memory>

namespace FlutterBridge::SecretChats {
namespace {

struct DhConfigCache {
	int32_t version = 0;
	int32_t g = 0;
	bytes::vector p;
};

Main::Session *gSession = nullptr;
uint64_t gSessionGen = 0;
DhConfigCache gDhConfig;
std::unique_ptr<base::Timer> gExpireTimer;

bool PeerInputValid(PeerData *peer) {
	if (!peer) {
		return false;
	}
	if (const auto *user = peer->asUser()) {
		return user->isSelf()
			|| user->accessHash() != 0
			|| (!user->isLoaded()
				&& user->owner().messageWithPeer(user->id) != nullptr);
	}
	return false;
}

std::string JsonToUtf8(const QJsonObject &o) {
	return QJsonDocument(o).toJson(QJsonDocument::Compact).toStdString();
}
QString I64Str(int64_t v) { return QString::number(static_cast<qlonglong>(v)); }
QString U64Str(uint64_t v) { return QString::number(static_cast<qulonglong>(v)); }

uint64_t ParseU64(const QJsonObject &obj, const QString &key) {
	const auto v = obj.value(key);
	if (v.isString()) {
		bool ok = false;
		const auto n = v.toString().trimmed().toULongLong(&ok);
		return ok ? static_cast<uint64_t>(n) : 0ULL;
	}
	const auto n = v.toInteger(0);
	return n > 0 ? static_cast<uint64_t>(n) : 0ULL;
}

QJsonObject ChatJson(Main::Session *s, const SecretChatRecord &c) {
	QJsonObject o;
	o[u"chatId"_q] = c.chatId;
	o[u"accessHash"_q] = I64Str(c.accessHash);
	o[u"peerUserId"_q] = U64Str(c.peerUserId);
	QString peerName;
	if (s && c.peerUserId) {
		if (auto *u = s->data().userLoaded(UserId(c.peerUserId))) peerName = u->name();
	}
	o[u"peerName"_q] = peerName;
	o[u"isAdmin"_q] = c.isAdmin;
	o[u"state"_q] = QString::fromStdString(c.state);
	o[u"layer"_q] = c.layer;
	o[u"keyFingerprint"_q] = I64Str(c.keyFingerprint);
	o[u"visualFingerprintHex"_q] = (c.state == "ready" && c.hasAuthKey && !c.gAOrB.empty())
		? QString::fromStdString(VisualFingerprintHex(c.authKey, c.gAOrB)) : QString();
	o[u"ttlSeconds"_q] = c.ttlSeconds;
	o[u"inSeqNo"_q] = c.inSeqNo;
	o[u"outSeqNo"_q] = c.outSeqNo;
	o[u"typing"_q] = (c.typing > Internal::NowUnix());
	o[u"updatedAt"_q] = static_cast<qint64>(c.updatedAt);
	return o;
}

QJsonObject MsgJson(const SecretMessageRecord &m) {
	QJsonObject o;
	o[u"randomId"_q] = I64Str(m.randomId);
	o[u"chatId"_q] = m.chatId;
	o[u"fromSelf"_q] = m.fromSelf;
	o[u"text"_q] = QString::fromStdString(m.text);
	o[u"replyToRandomId"_q] = I64Str(m.replyToRandomId);
	o[u"date"_q] = m.date;
	o[u"ttlSeconds"_q] = m.ttlSeconds;
	o[u"expireAt"_q] = static_cast<qint64>(m.expireAt);
	o[u"isService"_q] = m.isService;
	o[u"readByPeer"_q] = m.readByPeer;
	o[u"localRead"_q] = m.localRead;
	o[u"mediaKind"_q] = QString::fromStdString(m.mediaKind);
	o[u"mediaPath"_q] = QString::fromStdString(m.mediaPath);
	o[u"mediaMime"_q] = QString::fromStdString(m.mediaMime);
	o[u"mediaName"_q] = QString::fromStdString(m.mediaName);
	o[u"mediaSize"_q] = static_cast<qint64>(m.mediaSize);
	return o;
}

void ScheduleExpireTimer();

void RunExpireSweep() {
	if (!StoreIsOpen() || !gSession) return;
	const uint64_t acctId = gSession->userId().bare;
	const auto batch = PurgeExpiredMessages(Internal::NowUnix(), acctId);
	for (const auto chatId : batch.affectedChatIds) {
		if (const auto chat = GetChat(chatId, acctId)) {
			std::vector<int64_t> rids;
			for (const auto &[cid, rid] : batch.removed) if (cid == chatId) rids.push_back(rid);
			Internal::EmitChatUpdated(gSession, *chat, u"expired"_q, nullptr, &rids);
		}
	}
	ScheduleExpireTimer();
}

void ScheduleExpireTimer() {
	if (!gExpireTimer || !StoreIsOpen() || !gSession) return;
	const int64_t next = NextExpireAt(gSession->userId().bare);
	if (next <= 0) { gExpireTimer->cancel(); return; }
	const int64_t diffSec = std::clamp<int64_t>(next - Internal::NowUnix(), 1, 3600);
	gExpireTimer->callOnce(static_cast<crl::time>(diffSec * 1000));
}

void FetchDhConfig(Main::Session *s, uint64_t gen,
		std::function<void(bool, const bytes::vector&, const QString&)> cb) {
	s->api().request(MTPmessages_GetDhConfig(MTP_int(gDhConfig.version), MTP_int(kDhRandomSize))
	).done([s, gen, cb = std::move(cb)](const MTPmessages_DhConfig &res) {
		if (!Internal::IsAlive(s, gen)) return;
		bytes::vector seed;
		QString err;
		const bool ok = res.match([&](const MTPDmessages_dhConfig &d) {
			auto prime = bytes::make_vector(d.vp().v);
			if (!ValidateDhParams(prime, d.vg().v)) { err = u"BAD_DH_PRIME"_q; return false; }
			if (size_t(d.vrandom().v.size()) != kDhRandomSize) { err = u"BAD_DH_RANDOM"_q; return false; }
			gDhConfig.version = d.vversion().v; gDhConfig.g = d.vg().v; gDhConfig.p = std::move(prime);
			seed = bytes::make_vector(d.vrandom().v);
			return true;
		}, [&](const MTPDmessages_dhConfigNotModified &d) {
			if (gDhConfig.g <= 1 || gDhConfig.p.empty()) { err = u"DH_CONFIG_MISSING"_q; return false; }
			if (size_t(d.vrandom().v.size()) != kDhRandomSize) { err = u"BAD_DH_RANDOM"_q; return false; }
			seed = bytes::make_vector(d.vrandom().v);
			return true;
		});
		cb(ok, seed, err);
	}).fail([s, gen, cb = std::move(cb)](const MTP::Error &error) {
		if (Internal::IsAlive(s, gen)) cb(false, {}, error.type());
	}).send();
}

void SendService(Main::Session *s, uint64_t gen, SecretChatRecord chat, int64_t rid,
		std::function<bytes::vector(int32_t seqIn, int32_t seqOut)> encodePlainTl,
		const QString &action, const std::string &label, bool store,
		std::function<void(SecretChatRecord &cur, int32_t date)> onDone = nullptr) {
	if (!chat.hasAuthKey || chat.state != "ready") {
		Internal::EmitResult(action, chat.chatId, false, u"CHAT_NOT_READY"_q);
		return;
	}
	const uint64_t acctId = chat.accountUserId ? chat.accountUserId : s->userId().bare;
	chat.accountUserId = acctId;
	// Encrypt before reserving out_seq_no so local encryption failure leaves no gap.
	const auto plainTl = encodePlainTl(Internal::SeqIn(chat), Internal::SeqOut(chat));
	const auto wire = EncryptPayload(chat.authKey, chat.isAdmin, plainTl);
	if (wire.empty()) { Internal::EmitResult(action, chat.chatId, false, u"ENCRYPT_FAILED"_q); return; }
	if (!ReserveOutSeqNo(chat.chatId, acctId)) {
		Internal::EmitResult(action, chat.chatId, false, u"SEQ_RESERVE_FAILED"_q);
		return;
	}
	s->api().request(MTPmessages_SendEncryptedService(
		MTP_inputEncryptedChat(MTP_int(chat.chatId), MTP_long(chat.accessHash)),
		MTP_long(rid), MTP_bytes(wire))
	).done([s, gen, chat, rid, action, label, store, acctId, onDone = std::move(onDone)](
			const MTPmessages_SentEncryptedMessage &res) {
		if (!Internal::IsAlive(s, gen)) return;
		const int32_t date = Internal::SentDate(res);
		auto cur = GetChat(chat.chatId, acctId).value_or(chat);
		cur.updatedAt = std::max<int64_t>(cur.updatedAt, date);
		UpsertChat(cur);
		if (onDone) onDone(cur, date);
		if (store) {
			SecretMessageRecord m{ rid, chat.chatId, true, label, 0, date, 0, 0, true, false, false };
			InsertMessage(m);
			Internal::EmitChatUpdated(s, cur, u"message"_q, &m);
		} else if (!onDone) {
			Internal::EmitChatUpdated(s, cur, u"update"_q);
		}
		if (!action.isEmpty()) Internal::EmitResult(action, chat.chatId, true, QString(), rid);
	}).fail([s, gen, action, chat, rid](const MTP::Error &err) {
		if (Internal::IsAlive(s, gen) && !action.isEmpty()) {
			Internal::EmitResult(action, chat.chatId, false, err.type(), rid);
		}
	}).send();
}

void SendNotifyLayer(Main::Session *s, uint64_t gen, const SecretChatRecord &chat) {
	const int64_t rid = RandomInt64();
	SendService(
		s, gen, chat, rid,
		[rid](int32_t seqIn, int32_t seqOut) {
			return EncodeServiceNotifyLayer(seqIn, seqOut, rid, kSecretLayer);
		},
		QString(), {}, false);
}

void FinalizeAdminChat(Main::Session *s, uint64_t gen, SecretChatRecord rec,
		bytes::const_span peerGb, int64_t expectedFp, bytes::const_span prime, bool sendNotify) {
	const uint64_t acctId = rec.accountUserId ? rec.accountUserId : (s ? s->userId().bare : 0ULL);
	rec.accountUserId = acctId;
	MTP::AuthKey::Data key{};
	if (!ComputeSharedAuthKey(peerGb, rec.randomPower, prime, key)) {
		OPENSSL_cleanse(rec.randomPower.data(), rec.randomPower.size());
		rec.randomPower.clear();
		DiscardChat(rec.chatId, false, Internal::NowUnix(), acctId);
		if (s && Internal::IsAlive(s, gen)) {
			s->api().request(MTPmessages_DiscardEncryption(MTP_flags(0), MTP_int(rec.chatId))).send();
		}
		if (const auto d = GetChat(rec.chatId, acctId)) Internal::EmitChatUpdated(s, *d, u"dh_failed"_q);
		return;
	}
	const int64_t fp = ComputeKeyFingerprint(key);
	if (fp != expectedFp) {
		OPENSSL_cleanse(key.data(), key.size());
		OPENSSL_cleanse(rec.randomPower.data(), rec.randomPower.size());
		rec.randomPower.clear();
		DiscardChat(rec.chatId, false, Internal::NowUnix(), acctId);
		if (s && Internal::IsAlive(s, gen)) {
			s->api().request(MTPmessages_DiscardEncryption(MTP_flags(0), MTP_int(rec.chatId))).send();
		}
		if (const auto d = GetChat(rec.chatId, acctId)) Internal::EmitChatUpdated(s, *d, u"fingerprint_mismatch"_q);
		return;
	}
	rec.authKey = key; rec.hasAuthKey = true; rec.keyFingerprint = fp; rec.state = "ready";
	OPENSSL_cleanse(key.data(), key.size());
	OPENSSL_cleanse(rec.randomPower.data(), rec.randomPower.size());
	rec.randomPower.clear();
	UpsertChat(rec);
	Internal::EmitChatUpdated(s, rec, u"update"_q);
	if (sendNotify) SendNotifyLayer(s, gen, rec);
}

void ApplyChatUpdate(Main::Session *s, uint64_t gen, const MTPEncryptedChat &mtpChat,
		int32_t eventDate, bool notifyOnReady) {
	const uint64_t selfId = s ? s->userId().bare : 0ULL;
	const int64_t now = eventDate > 0 ? eventDate : Internal::NowUnix();
	auto fillRole = [&](SecretChatRecord &r, uint64_t adminId, uint64_t partId) {
		r.accountUserId = selfId;
		r.isAdmin = (adminId == selfId);
		r.peerUserId = r.isAdmin ? partId : adminId;
		r.updatedAt = std::max(r.updatedAt, now);
	};
	mtpChat.match([&](const MTPDencryptedChatEmpty &) {
	}, [&](const MTPDencryptedChatWaiting &d) {
		auto rec = GetChat(d.vid().v, selfId).value_or(SecretChatRecord{});
		if (rec.state == "discarded" || rec.hasAuthKey || rec.state == "ready") return;
		rec.chatId = d.vid().v; rec.accessHash = d.vaccess_hash().v;
		fillRole(rec, uint64_t(d.vadmin_id().v), uint64_t(d.vparticipant_id().v));
		rec.state = "waiting";
		UpsertChat(rec); Internal::EmitChatUpdated(s, rec, u"update"_q);
	}, [&](const MTPDencryptedChatRequested &d) {
		auto rec = GetChat(d.vid().v, selfId).value_or(SecretChatRecord{});
		if (rec.state == "discarded" || rec.hasAuthKey || rec.state == "ready") return;
		rec.chatId = d.vid().v; rec.accessHash = d.vaccess_hash().v;
		fillRole(rec, uint64_t(d.vadmin_id().v), uint64_t(d.vparticipant_id().v));
		rec.state = "requested"; rec.gAOrB = bytes::make_vector(d.vg_a().v);
		UpsertChat(rec); Internal::EmitChatUpdated(s, rec, u"update"_q);
	}, [&](const MTPDencryptedChat &d) {
		auto rec = GetChat(d.vid().v, selfId).value_or(SecretChatRecord{});
		if (rec.state == "discarded") return;
		rec.chatId = d.vid().v; rec.accessHash = d.vaccess_hash().v;
		fillRole(rec, uint64_t(d.vadmin_id().v), uint64_t(d.vparticipant_id().v));
		if (!rec.hasAuthKey && rec.isAdmin && !rec.randomPower.empty()) {
			if (!gDhConfig.p.empty()) {
				FinalizeAdminChat(s, gen, std::move(rec), bytes::make_span(d.vg_a_or_b().v),
					d.vkey_fingerprint().v, gDhConfig.p, notifyOnReady);
			} else {
				const auto gb = bytes::make_vector(d.vg_a_or_b().v);
				const int32_t cid = d.vid().v; const int64_t expFp = d.vkey_fingerprint().v;
				FetchDhConfig(s, gen, [=](bool ok, const bytes::vector &, const QString &) {
					if (!ok || gDhConfig.p.empty()) return;
					auto cur = GetChat(cid, selfId);
					if (cur && cur->state != "discarded" && !cur->hasAuthKey && !cur->randomPower.empty()) {
						FinalizeAdminChat(s, gen, std::move(*cur), gb, expFp, gDhConfig.p, notifyOnReady);
					}
				});
			}
			return;
		}
		if (rec.hasAuthKey && rec.keyFingerprint == d.vkey_fingerprint().v) rec.state = "ready";
		else if (!rec.hasAuthKey) rec.keyFingerprint = d.vkey_fingerprint().v;
		UpsertChat(rec); Internal::EmitChatUpdated(s, rec, u"update"_q);
	}, [&](const MTPDencryptedChatDiscarded &d) {
		DiscardChat(d.vid().v, d.is_history_deleted(), now, selfId);
		if (const auto rec = GetChat(d.vid().v, selfId)) Internal::EmitChatUpdated(s, *rec, u"discarded"_q);
	});
}

bool ProcessIncoming(Main::Session *s, const MTPEncryptedMessage &mtpMsg) {
	const uint64_t acctId = s ? s->userId().bare : 0ULL;
	int32_t chatId = 0, date = 0; int64_t outerRid = 0;
	bytes::const_span wire;
	Internal::EncryptedFileRef encFile;
	mtpMsg.match([&](const MTPDencryptedMessage &d) {
		chatId = d.vchat_id().v; date = d.vdate().v; outerRid = d.vrandom_id().v;
		wire = bytes::make_span(d.vbytes().v);
		d.vfile().match([&](const MTPDencryptedFile &f) {
			encFile.present = true;
			encFile.id = f.vid().v;
			encFile.accessHash = f.vaccess_hash().v;
			encFile.size = f.vsize().v;
			encFile.dcId = f.vdc_id().v;
			encFile.keyFingerprint = f.vkey_fingerprint().v;
		}, [](const MTPDencryptedFileEmpty &) {});
	}, [&](const MTPDencryptedMessageService &d) {
		chatId = d.vchat_id().v; date = d.vdate().v; outerRid = d.vrandom_id().v;
		wire = bytes::make_span(d.vbytes().v);
	});
	auto chatOpt = GetChat(chatId, acctId);
	if (!chatOpt) return false;
	// Permanently discarded/invalid/stale/replayed messages must return true so qts is ACKed.
	if (chatOpt->state == "discarded") return true;
	if (!chatOpt->hasAuthKey || chatOpt->state != "ready") return false;
	auto &chat = *chatOpt;
	const auto plain = DecryptPayload(chat.authKey, chat.isAdmin, wire);
	if (!plain) return true;
	const auto dec = DecodeLayerMessage(*plain);
	if (!dec) return true;
	if (dec->hasLayerHeader) {
		const int32_t peerOutParity = chat.isAdmin ? 0 : 1;
		const int32_t peerInParity = chat.isAdmin ? 1 : 0;
		if (dec->outSeqNo < 0 || dec->inSeqNo < 0
				|| (dec->outSeqNo & 1) != peerOutParity
				|| (dec->inSeqNo & 1) != peerInParity
				|| dec->outSeqNo < Internal::SeqIn(chat)) {
			return true;
		}
		chat.inSeqNo = (dec->outSeqNo / 2) + 1;
		chat.layer = std::max(chat.layer, dec->layer);
	}
	chat.updatedAt = std::max<int64_t>(chat.updatedAt, date);
	chat.typing = 0;
	const int64_t rid = dec->randomId ? dec->randomId : outerRid;

	if (dec->isService) {
		switch (dec->actionKind) {
		case ServiceActionKind::SetMessageTtl: {
			chat.ttlSeconds = std::max<int32_t>(0, dec->actionInt);
			UpsertChat(chat);
			const std::string lbl = chat.ttlSeconds > 0
				? ("Self-destruct timer set to " + std::to_string(chat.ttlSeconds) + "s")
				: "Self-destruct timer disabled";
			SecretMessageRecord m{ rid, chatId, false, lbl, 0, date, 0, 0, true, false, false };
			InsertMessage(m); Internal::EmitChatUpdated(s, chat, u"ttl"_q, &m);
		} break;
		case ServiceActionKind::DeleteMessages:
			UpsertChat(chat); DeleteMessages(chatId, dec->actionRandomIds, acctId);
			Internal::EmitChatUpdated(s, chat, u"deleted"_q, nullptr, &dec->actionRandomIds);
			break;
		case ServiceActionKind::FlushHistory:
			UpsertChat(chat); FlushChatMessages(chatId, acctId);
			Internal::EmitChatUpdated(s, chat, u"flushed"_q);
			break;
		case ServiceActionKind::NotifyLayer:
			chat.layer = std::max(chat.layer, dec->actionInt);
			UpsertChat(chat); Internal::EmitChatUpdated(s, chat, u"update"_q);
			break;
		case ServiceActionKind::ScreenshotMessages: {
			UpsertChat(chat);
			SecretMessageRecord m{ rid, chatId, false, "Peer took a screenshot", 0, date, 0, 0, true, false, false };
			InsertMessage(m); Internal::EmitChatUpdated(s, chat, u"message"_q, &m);
		} break;
		default: UpsertChat(chat); break;
		}
		return true;
	}
	UpsertChat(chat);
	const int32_t ttl = dec->ttlSeconds > 0 ? dec->ttlSeconds : chat.ttlSeconds;
	SecretMessageRecord m;
	m.randomId = rid; m.chatId = chatId; m.fromSelf = false;
	m.text = dec->text; m.replyToRandomId = dec->replyToRandomId;
	m.date = date; m.ttlSeconds = ttl;

	const bool isSupportedMedia = (dec->media.kind == DecryptedMediaKind::Photo
		|| dec->media.kind == DecryptedMediaKind::Document);
	if (isSupportedMedia && encFile.present) {
		const bool validKey = (dec->media.key.size() == Internal::kFileKeySize
			&& dec->media.iv.size() == Internal::kFileKeySize);
		const bool validSize = (encFile.size > 0 && encFile.size <= Internal::kMaxDownloadMediaBytes
			&& (encFile.size % int64_t(Internal::kAesBlock)) == 0
			&& dec->media.size >= 0 && dec->media.size <= encFile.size);
		const bool validFp = validKey
			&& (Internal::ComputeFileKeyFingerprint(dec->media.key.data(), dec->media.iv.data())
				== encFile.keyFingerprint);
		if (validKey && validSize && validFp) {
			m.mediaKind = (dec->media.kind == DecryptedMediaKind::Photo) ? "photo" : "file";
			m.mediaMime = dec->media.mimeType.empty()
				? (m.mediaKind == "photo" ? "image/jpeg" : "application/octet-stream")
				: dec->media.mimeType;
			m.mediaName = Internal::SanitizeFileName(
				dec->media.fileName, m.mediaKind == "photo" ? "photo.jpg" : "file");
			m.mediaSize = dec->media.size > 0 ? dec->media.size : encFile.size;
			InsertMessage(m);
			Internal::EmitChatUpdated(s, chat, u"message"_q, &m);
			if (s == gSession) {
				Internal::StartEncryptedMediaDownload(s, gSessionGen, chat, rid, date, encFile, dec->media);
			}
			return true;
		}
		m.text = Internal::UnavailableText(dec->media.caption.empty() ? dec->text : dec->media.caption);
		InsertMessage(m);
		Internal::EmitChatUpdated(s, chat, u"message"_q, &m);
		return true;
	}
	if (m.text.empty() && (dec->hasMedia || encFile.present)) {
		m.text = isSupportedMedia ? Internal::UnavailableText({}) : std::string("[Encrypted media]");
	}
	InsertMessage(m);
	Internal::EmitChatUpdated(s, chat, u"message"_q, &m);
	return true;
}

void HandleRequest(Main::Session *s, uint64_t gen, const QJsonObject &obj) {
	const uint64_t uid = ParseU64(obj, u"userId"_q);
	auto *user = uid ? s->data().userLoaded(UserId(uid)) : nullptr;
	if (!user) { Internal::EmitResult(u"secret_request"_q, 0, false, u"USER_NOT_FOUND"_q); return; }
	if (!PeerInputValid(user)) { Internal::EmitResult(u"secret_request"_q, 0, false, u"INVALID_PEER_INPUT"_q); return; }
	const auto inputUser = user->inputUser();
	FetchDhConfig(s, gen, [=](bool ok, const bytes::vector &seed, const QString &err) {
		if (!ok) { Internal::EmitResult(u"secret_request"_q, 0, false, err); return; }
		auto dh = GenerateDhKeyPair(gDhConfig.g, gDhConfig.p, seed);
		if (dh.publicKey.empty() || dh.randomPower.empty()) {
			if (!dh.randomPower.empty()) OPENSSL_cleanse(dh.randomPower.data(), dh.randomPower.size());
			Internal::EmitResult(u"secret_request"_q, 0, false, u"DH_KEYGEN_FAILED"_q);
			return;
		}
		auto pubKey = std::move(dh.publicKey);
		auto randPower = std::shared_ptr<bytes::vector>(
			new bytes::vector(std::move(dh.randomPower)),
			[](bytes::vector *v) {
				if (v) {
					if (!v->empty()) OPENSSL_cleanse(v->data(), v->size());
					delete v;
				}
			});
		s->api().request(MTPmessages_RequestEncryption(inputUser, MTP_int(RandomInt32()), MTP_bytes(pubKey))
		).done([=](const MTPEncryptedChat &res) {
			if (!Internal::IsAlive(s, gen)) return;
			int32_t chatId = 0;
			res.match([&](const MTPDencryptedChatWaiting &d) {
				chatId = d.vid().v;
				SecretChatRecord rec;
				rec.chatId = chatId; rec.accessHash = d.vaccess_hash().v;
				rec.peerUserId = uint64_t(d.vparticipant_id().v); rec.isAdmin = true;
				rec.state = "waiting"; rec.layer = kSecretLayer;
				rec.gAOrB = pubKey; rec.randomPower = *randPower; rec.updatedAt = d.vdate().v;
				rec.accountUserId = s->userId().bare;
				UpsertChat(rec);
				if (!rec.randomPower.empty()) OPENSSL_cleanse(rec.randomPower.data(), rec.randomPower.size());
				rec.randomPower.clear();
				Internal::EmitChatUpdated(s, rec, u"update"_q);
			}, [](const auto &) {});
			Internal::EmitResult(u"secret_request"_q, chatId, chatId != 0,
				chatId != 0 ? QString() : u"UNEXPECTED_RESPONSE"_q);
		}).fail([=](const MTP::Error &error) {
			if (Internal::IsAlive(s, gen)) Internal::EmitResult(u"secret_request"_q, 0, false, error.type());
		}).send();
	});
}

void HandleAccept(Main::Session *s, uint64_t gen, const QJsonObject &obj) {
	const uint64_t acctId = s->userId().bare;
	const int32_t chatId = Internal::ParseChatId(obj);
	const auto chatOpt = GetChat(chatId, acctId);
	if (!chatOpt || chatOpt->state != "requested" || chatOpt->isAdmin || chatOpt->gAOrB.empty()) {
		Internal::EmitResult(u"secret_accept"_q, chatId, false, u"CHAT_NOT_REQUESTED"_q);
		return;
	}
	const auto chat = *chatOpt;
	FetchDhConfig(s, gen, [=](bool ok, const bytes::vector &seed, const QString &err) {
		if (!ok) { Internal::EmitResult(u"secret_accept"_q, chatId, false, err); return; }
		auto dh = GenerateDhKeyPair(gDhConfig.g, gDhConfig.p, seed);
		MTP::AuthKey::Data key{};
		const bool sharedOk = !dh.publicKey.empty()
			&& ComputeSharedAuthKey(chat.gAOrB, dh.randomPower, gDhConfig.p, key);
		if (!dh.randomPower.empty()) {
			OPENSSL_cleanse(dh.randomPower.data(), dh.randomPower.size());
			dh.randomPower.clear();
		}
		if (!sharedOk) {
			OPENSSL_cleanse(key.data(), key.size());
			Internal::EmitResult(u"secret_accept"_q, chatId, false, u"DH_SHARED_FAILED"_q);
			return;
		}
		const int64_t fp = ComputeKeyFingerprint(key);
		s->api().request(MTPmessages_AcceptEncryption(
			MTP_inputEncryptedChat(MTP_int(chat.chatId), MTP_long(chat.accessHash)),
			MTP_bytes(dh.publicKey), MTP_long(fp))
		).done([=](const MTPEncryptedChat &res) mutable {
			if (!Internal::IsAlive(s, gen)) { OPENSSL_cleanse(key.data(), key.size()); return; }
			const bool valid = res.match([&](const MTPDencryptedChat &d) {
				return d.vkey_fingerprint().v == fp;
			}, [](const auto &) { return false; });
			if (!valid) {
				OPENSSL_cleanse(key.data(), key.size());
				DiscardChat(chatId, false, Internal::NowUnix(), acctId);
				Internal::EmitResult(u"secret_accept"_q, chatId, false, u"FINGERPRINT_MISMATCH"_q);
				return;
			}
			auto cur = GetChat(chatId, acctId).value_or(chat);
			cur.accountUserId = acctId;
			cur.authKey = key; cur.hasAuthKey = true; cur.keyFingerprint = fp;
			OPENSSL_cleanse(key.data(), key.size());
			if (!cur.randomPower.empty()) OPENSSL_cleanse(cur.randomPower.data(), cur.randomPower.size());
			cur.state = "ready"; cur.layer = kSecretLayer; cur.randomPower.clear(); cur.updatedAt = Internal::NowUnix();
			UpsertChat(cur);
			ApplyChatUpdate(s, gen, res, 0, false);
			SendNotifyLayer(s, gen, cur);
			Internal::EmitResult(u"secret_accept"_q, chatId, true);
		}).fail([=](const MTP::Error &error) mutable {
			OPENSSL_cleanse(key.data(), key.size());
			if (Internal::IsAlive(s, gen)) Internal::EmitResult(u"secret_accept"_q, chatId, false, error.type());
		}).send();
	});
}

void HandleSend(Main::Session *s, uint64_t gen, const QJsonObject &obj) {
	const uint64_t acctId = s->userId().bare;
	const int32_t chatId = Internal::ParseChatId(obj);
	const auto text = obj.value(u"text"_q).toString().toStdString();
	const int64_t replyTo = Internal::ParseI64(obj, u"replyToRandomId"_q);
	const bool silent = obj.value(u"silent"_q).toBool(false);
	const auto chatOpt = GetChat(chatId, acctId);
	if (!chatOpt || !chatOpt->hasAuthKey || chatOpt->state != "ready") {
		Internal::EmitResult(u"secret_send"_q, chatId, false, u"CHAT_NOT_READY"_q); return;
	}
	if (text.empty()) { Internal::EmitResult(u"secret_send"_q, chatId, false, u"EMPTY_TEXT"_q); return; }
	auto chat = *chatOpt;
	chat.accountUserId = acctId;
	const int64_t rid = RandomInt64();
	// Encrypt before reserving out_seq_no so local encryption failure leaves no gap.
	const auto wire = EncryptPayload(chat.authKey, chat.isAdmin,
		EncodeTextLayer(Internal::SeqIn(chat), Internal::SeqOut(chat), rid, chat.ttlSeconds, text, replyTo));
	if (wire.empty()) { Internal::EmitResult(u"secret_send"_q, chatId, false, u"ENCRYPT_FAILED"_q); return; }
	if (!ReserveOutSeqNo(chatId, acctId)) {
		Internal::EmitResult(u"secret_send"_q, chatId, false, u"SEQ_RESERVE_FAILED"_q);
		return;
	}
	using Flag = MTPmessages_SendEncrypted::Flag;
	s->api().request(MTPmessages_SendEncrypted(
		MTP_flags(silent ? Flag::f_silent : Flag(0)),
		MTP_inputEncryptedChat(MTP_int(chat.chatId), MTP_long(chat.accessHash)),
		MTP_long(rid), MTP_bytes(wire))
	).done([=](const MTPmessages_SentEncryptedMessage &res) {
		if (!Internal::IsAlive(s, gen)) return;
		const int32_t date = Internal::SentDate(res);
		auto cur = GetChat(chatId, acctId).value_or(chat);
		cur.updatedAt = std::max<int64_t>(cur.updatedAt, date);
		UpsertChat(cur);
		SecretMessageRecord m{ rid, chatId, true, text, replyTo, date, cur.ttlSeconds, 0, false, false, false };
		InsertMessage(m);
		Internal::EmitChatUpdated(s, cur, u"message"_q, &m);
		Internal::EmitResult(u"secret_send"_q, chatId, true, QString(), rid);
	}).fail([=](const MTP::Error &error) {
		if (Internal::IsAlive(s, gen)) Internal::EmitResult(u"secret_send"_q, chatId, false, error.type(), rid);
	}).send();
}

} // namespace

namespace Internal {

int64_t NowUnix() { return static_cast<int64_t>(base::unixtime::now()); }
int32_t SeqOut(const SecretChatRecord &c) { return 2 * c.outSeqNo + (c.isAdmin ? 1 : 0); }
int32_t SeqIn(const SecretChatRecord &c) { return 2 * c.inSeqNo + (c.isAdmin ? 0 : 1); }
bool IsAlive(Main::Session *s, uint64_t gen) { return s && gSession == s && gSessionGen == gen; }

int64_t ParseI64(const QJsonObject &obj, const QString &key) {
	const auto v = obj.value(key);
	if (v.isString()) {
		bool ok = false;
		const auto n = v.toString().trimmed().toLongLong(&ok);
		return ok ? static_cast<int64_t>(n) : 0LL;
	}
	return static_cast<int64_t>(v.toInteger(0));
}

int32_t ParseChatId(const QJsonObject &obj) {
	return static_cast<int32_t>(ParseI64(obj, u"chatId"_q));
}

int32_t SentDate(const MTPmessages_SentEncryptedMessage &res) {
	return res.match([](const MTPDmessages_sentEncryptedMessage &d) { return d.vdate().v; },
		[](const MTPDmessages_sentEncryptedFile &d) { return d.vdate().v; });
}

void EmitResult(const QString &action, int32_t chatId, bool ok,
		const QString &error, int64_t randomId) {
	QJsonObject o;
	o[u"action"_q] = action; o[u"chatId"_q] = chatId; o[u"ok"_q] = ok; o[u"error"_q] = error;
	if (randomId != 0) o[u"randomId"_q] = I64Str(randomId);
	PostJsonEvent("secret_action_result", JsonToUtf8(o));
}

void EmitChatUpdated(Main::Session *s, const SecretChatRecord &chat, const QString &reason,
		const SecretMessageRecord *msg, const std::vector<int64_t> *removed) {
	if (s != gSession) return;
	QJsonObject o;
	o[u"chat"_q] = ChatJson(s, chat);
	o[u"reason"_q] = reason;
	if (msg) o[u"message"_q] = MsgJson(*msg);
	if (removed && !removed->empty()) {
		QJsonArray ids;
		for (const auto rid : *removed) ids.append(I64Str(rid));
		o[u"removedRandomIds"_q] = ids;
	}
	PostJsonEvent("secret_chat_updated", JsonToUtf8(o));
}

} // namespace Internal

void Init(const std::string &workDirUtf8) {
	if (StoreInit(workDirUtf8)) {
		if (!gExpireTimer) gExpireTimer = std::make_unique<base::Timer>([] { RunExpireSweep(); });
		ScheduleExpireTimer();
	}
}

void OnSessionChanged(Main::Session *session) {
	gSession = session; gSessionGen += 1; gDhConfig = DhConfigCache{};
	StoreSetAccountUserId(session ? session->userId().bare : 0ULL);
	if (session && StoreIsOpen()) {
		ScheduleExpireTimer();
	} else if (gExpireTimer) {
		gExpireTimer->cancel();
	}
}

void Shutdown() {
	gSession = nullptr; gSessionGen += 1; gDhConfig = DhConfigCache{};
	StoreSetAccountUserId(0ULL);
	if (gExpireTimer) { gExpireTimer->cancel(); gExpireTimer.reset(); }
	StoreShutdown();
}

void HandleUpdate(Main::Session *session, const MTPUpdate &update) {
	if (!StoreIsOpen() || !session) return;
	const uint64_t gen = gSessionGen;
	const uint64_t acctId = session->userId().bare;
	switch (update.type()) {
	case mtpc_updateNewEncryptedMessage: {
		const auto &d = update.c_updateNewEncryptedMessage();
		if (ProcessIncoming(session, d.vmessage()) && d.vqts().v > 0) {
			session->api().request(MTPmessages_ReceivedQueue(d.vqts())).send();
		}
	} break;
	case mtpc_updateEncryptedChatTyping: {
		const int32_t chatId = update.c_updateEncryptedChatTyping().vchat_id().v;
		const int64_t until = Internal::NowUnix() + 6;
		UpdateChatTyping(chatId, until, acctId);
		if (session == gSession) {
			QJsonObject o;
			o[u"chatId"_q] = chatId; o[u"typing"_q] = true; o[u"until"_q] = static_cast<qint64>(until);
			PostJsonEvent("secret_chat_typing", JsonToUtf8(o));
		}
	} break;
	case mtpc_updateEncryption: {
		const auto &d = update.c_updateEncryption();
		ApplyChatUpdate(session, gen, d.vchat(), d.vdate().v, true);
	} break;
	case mtpc_updateEncryptedMessagesRead: {
		const auto &d = update.c_updateEncryptedMessagesRead();
		MarkReadByPeer(d.vchat_id().v, d.vmax_date().v, Internal::NowUnix(), acctId);
		if (session == gSession) {
			ScheduleExpireTimer();
			if (const auto chat = GetChat(d.vchat_id().v, acctId)) Internal::EmitChatUpdated(session, *chat, u"read"_q);
		}
	} break;
	default: break;
	}
}

void HandleDifferenceEncryptedMessages(
		Main::Session *session, const MTPVector<MTPEncryptedMessage> &messages) {
	if (!StoreIsOpen() || !session) return;
	for (const auto &msg : messages.v) ProcessIncoming(session, msg);
}

void HandleAction(Main::Session *session, const QJsonObject &obj) {
	const QString action = obj.value(u"action"_q).toString();
	const int32_t chatId = Internal::ParseChatId(obj);
	if (!session || !StoreIsOpen()) {
		Internal::EmitResult(action, chatId, false, u"STORE_UNAVAILABLE"_q); return;
	}
	const uint64_t gen = gSessionGen;
	const uint64_t acctId = session->userId().bare;
	if (action == u"secret_list"_q) {
		QJsonArray arr;
		for (const auto &c : ListChats(acctId)) arr.append(ChatJson(session, c));
		QJsonObject out; out[u"chats"_q] = arr;
		PostJsonEvent("secret_chats_list", JsonToUtf8(out));
	} else if (action == u"secret_messages"_q) {
		bool hasMore = false;
		const auto msgs = ListMessages(chatId, static_cast<int32_t>(Internal::ParseI64(obj, u"beforeDate"_q)),
			Internal::ParseI64(obj, u"beforeRandomId"_q), obj.value(u"limit"_q).toInt(50), &hasMore, acctId);
		QJsonArray arr;
		for (const auto &m : msgs) arr.append(MsgJson(m));
		QJsonObject out;
		out[u"chatId"_q] = chatId; out[u"hasMore"_q] = hasMore; out[u"messages"_q] = arr;
		PostJsonEvent("secret_messages_page", JsonToUtf8(out));
	} else if (action == u"secret_request"_q) {
		HandleRequest(session, gen, obj);
	} else if (action == u"secret_accept"_q) {
		HandleAccept(session, gen, obj);
	} else if (action == u"secret_send"_q) {
		HandleSend(session, gen, obj);
	} else if (action == u"secret_send_media"_q || action == u"send_media"_q) {
		Internal::HandleSendMedia(session, gen, action, obj);
	} else if (action == u"secret_discard"_q) {
		const bool del = obj.value(u"deleteHistory"_q).toBool(true);
		using Flag = MTPmessages_DiscardEncryption::Flag;
		session->api().request(MTPmessages_DiscardEncryption(
			MTP_flags(del ? Flag::f_delete_history : Flag(0)), MTP_int(chatId))
		).done([=](const MTPBool &) {
			if (!Internal::IsAlive(session, gen)) return;
			DiscardChat(chatId, del, Internal::NowUnix(), acctId);
			if (const auto c = GetChat(chatId, acctId)) Internal::EmitChatUpdated(session, *c, u"discarded"_q);
			Internal::EmitResult(action, chatId, true);
		}).fail([=](const MTP::Error &e) {
			if (Internal::IsAlive(session, gen)) Internal::EmitResult(action, chatId, false, e.type());
		}).send();
	} else if (action == u"secret_delete"_q) {
		const auto c = GetChat(chatId, acctId);
		if (!c || !c->hasAuthKey || c->state != "ready") {
			Internal::EmitResult(action, chatId, false, u"CHAT_NOT_READY"_q); return;
		}
		std::vector<int64_t> ids;
		for (const auto &v : obj.value(u"randomIds"_q).toArray()) {
			const int64_t id = v.isString() ? v.toString().trimmed().toLongLong()
				: static_cast<int64_t>(v.toInteger(0));
			if (id != 0) ids.push_back(id);
		}
		if (ids.empty()) { Internal::EmitResult(action, chatId, false, u"EMPTY_IDS"_q); return; }
		const int64_t rid = RandomInt64();
		SendService(
			session, gen, *c, rid,
			[rid, ids](int32_t seqIn, int32_t seqOut) {
				return EncodeServiceDeleteMessages(seqIn, seqOut, rid, ids);
			},
			action, {}, false,
			[session, chatId, acctId, ids](SecretChatRecord &cur, int32_t) {
				DeleteMessages(chatId, ids, acctId);
				Internal::EmitChatUpdated(session, cur, u"deleted"_q, nullptr, &ids);
			});
	} else if (action == u"secret_set_ttl"_q) {
		const auto c = GetChat(chatId, acctId);
		if (!c || !c->hasAuthKey || c->state != "ready") {
			Internal::EmitResult(action, chatId, false, u"CHAT_NOT_READY"_q); return;
		}
		const int32_t ttl = std::max<int32_t>(0, obj.value(u"ttlSeconds"_q).toInt(0));
		const int64_t rid = RandomInt64();
		const std::string lbl = ttl > 0
			? ("Self-destruct timer set to " + std::to_string(ttl) + "s") : "Self-destruct timer disabled";
		SendService(
			session, gen, *c, rid,
			[rid, ttl](int32_t seqIn, int32_t seqOut) {
				return EncodeServiceSetTtl(seqIn, seqOut, rid, ttl);
			},
			action, lbl, true,
			[ttl](SecretChatRecord &cur, int32_t) {
				cur.ttlSeconds = ttl;
				UpsertChat(cur);
			});
	} else if (action == u"secret_read"_q) {
		const auto c = GetChat(chatId, acctId);
		if (!c) { Internal::EmitResult(action, chatId, false, u"CHAT_NOT_FOUND"_q); return; }
		int32_t maxDate = static_cast<int32_t>(Internal::ParseI64(obj, u"maxDate"_q));
		if (maxDate <= 0) maxDate = GetMaxIncomingDate(chatId, acctId);
		if (maxDate <= 0) { Internal::EmitResult(action, chatId, true); return; }
		const uint64_t peerIdRaw = c->peerUserId
			? static_cast<uint64_t>(peerFromUser(UserId(c->peerUserId)).value)
			: 0ULL;
		if (AyuShouldSuppressRead()
				&& !(peerIdRaw != 0 && AyuConsumeOneShotRead(peerIdRaw, acctId))) {
			Internal::EmitResult(action, chatId, true);
			return;
		}
		session->api().request(MTPmessages_ReadEncryptedHistory(
			MTP_inputEncryptedChat(MTP_int(chatId), MTP_long(c->accessHash)), MTP_int(maxDate))
		).done([=](const MTPBool &) {
			if (!Internal::IsAlive(session, gen)) return;
			MarkLocalRead(chatId, maxDate, Internal::NowUnix(), acctId); ScheduleExpireTimer();
			if (const auto u = GetChat(chatId, acctId)) Internal::EmitChatUpdated(session, *u, u"read"_q);
			Internal::EmitResult(action, chatId, true);
		}).fail([=](const MTP::Error &e) {
			if (Internal::IsAlive(session, gen)) Internal::EmitResult(action, chatId, false, e.type());
		}).send();
	} else if (action == u"secret_typing"_q) {
		const auto c = GetChat(chatId, acctId);
		if (!c) { Internal::EmitResult(action, chatId, false, u"CHAT_NOT_FOUND"_q); return; }
		if (AyuShouldSuppressTyping()) {
			Internal::EmitResult(action, chatId, true);
			return;
		}
		session->api().request(MTPmessages_SetEncryptedTyping(
			MTP_inputEncryptedChat(MTP_int(chatId), MTP_long(c->accessHash)),
			MTP_bool(obj.value(u"typing"_q).toBool(true)))
		).done([=](const MTPBool &) {
			if (Internal::IsAlive(session, gen)) Internal::EmitResult(action, chatId, true);
		}).fail([=](const MTP::Error &e) {
			if (Internal::IsAlive(session, gen)) Internal::EmitResult(action, chatId, false, e.type());
		}).send();
	} else if (action == u"secret_flush"_q) {
		const auto c = GetChat(chatId, acctId);
		if (!c || !c->hasAuthKey || c->state != "ready") {
			Internal::EmitResult(action, chatId, false, u"CHAT_NOT_READY"_q); return;
		}
		const int64_t rid = RandomInt64();
		SendService(
			session, gen, *c, rid,
			[rid](int32_t seqIn, int32_t seqOut) {
				return EncodeServiceFlushHistory(seqIn, seqOut, rid);
			},
			action, {}, false,
			[session, chatId, acctId](SecretChatRecord &cur, int32_t) {
				FlushChatMessages(chatId, acctId);
				Internal::EmitChatUpdated(session, cur, u"flushed"_q);
			});
	} else {
		Internal::EmitResult(action, chatId, false, u"UNKNOWN_ACTION"_q);
	}
}

} // namespace FlutterBridge::SecretChats
