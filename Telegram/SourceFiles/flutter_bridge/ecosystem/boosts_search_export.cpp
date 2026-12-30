#include "flutter_bridge/bridge_controller.h"

#include "base/openssl_help.h"
#include "core/file_utilities.h"
#include "data/components/gift_auctions.h"
#include "data/data_user_wallet_card.h"
#include "export/export_controller.h"
#include "export/export_settings.h"
#include "export/output/export_output_abstract.h"
#include "iv/iv_data.h"
#include "iv/iv_rich_page.h"
#include "lang/lang_keys.h"
#include "main/main_app_config.h"
#include "mtproto/mtproto_config.h"
#include "ui/chat/chat_style.h"
#include "wallet/wallet_address.h"
#include "wallet/wallet_collectible_record.h"
#include "wallet/wallet_key_protection.h"
#include "wallet/wallet_onramp.h"
#include "wallet/wallet_own_card.h"
#include "wallet/wallet_panel.h"
#include "wallet/wallet_rates.h"
#include "wallet/wallet_session.h"
#include "wallet/wallet_session_deposit.h"
#include "wallet/wallet_session_served.h"
#include "wallet/wallet_session_staking.h"
#include "wallet/wallet_ton_connect.h"
#include "wallet/wallet_ton_connect_emulation.h"
#include "wallet/wallet_ton_connect_link.h"
#include "wallet/wallet_unlock.h"
#include "wallet/wallet_vault.h"

#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QLocale>
#include <QRegularExpression>
#include <QStandardPaths>
#include <QTextStream>

#include <cmath>
#include <exception>

#include "flutter_bridge/bridge_common.h"

namespace FlutterBridge::detail {

namespace {

MTPMessagesFilter SearchFilterFromTab(const std::string &tab) {
	if (tab == "media") {
		return MTP_inputMessagesFilterPhotoVideo();
	} else if (tab == "photos") {
		return MTP_inputMessagesFilterPhotos();
	} else if (tab == "videos") {
		return MTP_inputMessagesFilterVideo();
	} else if (tab == "files") {
		return MTP_inputMessagesFilterDocument();
	} else if (tab == "links") {
		return MTP_inputMessagesFilterUrl();
	} else if (tab == "music") {
		return MTP_inputMessagesFilterMusic();
	} else if (tab == "voice") {
		return MTP_inputMessagesFilterRoundVoice();
	} else if (tab == "polls") {
		return MTP_inputMessagesFilterPoll();
	}
	return MTP_inputMessagesFilterEmpty();
}

QString ExportMediaLabel(const MTPMessageMedia &media) {
	return media.match([](const MTPDmessageMediaPhoto &) {
		return u"photo"_q;
	}, [](const MTPDmessageMediaDocument &) {
		return u"document"_q;
	}, [](const MTPDmessageMediaWebPage &) {
		return u"webpage"_q;
	}, [](const MTPDmessageMediaPoll &) {
		return u"poll"_q;
	}, [](const MTPDmessageMediaGeo &) {
		return u"location"_q;
	}, [](const MTPDmessageMediaContact &) {
		return u"contact"_q;
	}, [](const MTPDmessageMediaDice &) {
		return u"dice"_q;
	}, [](const auto &) {
		return QString();
	});
}

QString SanitizeFilenameSlug(const QString &raw) {
	QString s = raw.trimmed();
	static const QRegularExpression kUnsafe(u"[^a-zA-Z0-9_-]+"_q);
	s.replace(kUnsafe, u"_"_q);
	s = s.left(40);
	while (s.startsWith('_')) s.remove(0, 1);
	while (s.endsWith('_')) s.chop(1);
	return s.isEmpty() ? u"chat"_q : s;
}

int ParseFloodWaitSeconds(const QString &errorType) {
	if (!errorType.startsWith(u"FLOOD_WAIT_"_q)) {
		return 0;
	}
	bool ok = false;
	const int secs = errorType.mid(11).toInt(&ok);
	return ok ? std::clamp(secs, 1, 60) : 5;
}

struct ExportEntry {
	int64_t id = 0;
	int64_t date = 0;
	QString sender;
	QString text;
	QString mediaType;
};

struct ExportJobState {
	PeerId peerId;
	QString peerTitle;
	QString format;
	int32_t limit = 500;
	int32_t offsetId = 0;
	int32_t totalEstimate = 0;
	std::vector<ExportEntry> entries;
};

bool WriteExportFile(const ExportJobState &job, QString &outPath, QString &outError) {
	QString baseDir = QStandardPaths::writableLocation(
		QStandardPaths::DownloadLocation);
	if (baseDir.isEmpty()) {
		baseDir = QDir::homePath() + u"/Downloads"_q;
	}
	if (!QDir().mkpath(baseDir)) {
		outError = u"Failed to create Downloads directory"_q;
		return false;
	}
	const auto slug = SanitizeFilenameSlug(job.peerTitle);
	const auto ts = QDateTime::currentDateTime().toString(u"yyyyMMdd_HHmmss"_q);
	const bool isHtml = (job.format == u"html"_q);
	const auto fileName = QStringLiteral("exteraGram_export_%1_%2.%3")
		.arg(slug, ts, isHtml ? u"html"_q : u"json"_q);
	outPath = baseDir + u"/"_q + fileName;

	QFile f(outPath);
	if (!f.open(QIODevice::WriteOnly | QIODevice::Truncate | QIODevice::Text)) {
		outError = u"Cannot write export file: "_q + f.errorString();
		return false;
	}

	// Entries were fetched newest-first; emit chronologically.
	if (isHtml) {
		QTextStream tsOut(&f);
		tsOut.setEncoding(QStringConverter::Utf8);
		tsOut << "<!DOCTYPE html><html><head><meta charset=\"utf-8\">"
			<< "<title>" << job.peerTitle.toHtmlEscaped() << " — Chat Export</title>"
			<< "<style>body{font-family:system-ui,-apple-system,sans-serif;background:#10141b;color:#e6edf5;"
			<< "max-width:860px;margin:0 auto;padding:24px;line-height:1.45;}"
			<< "h1{font-size:20px;margin:0 0 18px;}"
			<< ".msg{padding:10px 14px;margin:8px 0;background:#19202b;border-radius:12px;}"
			<< ".meta{font-size:12px;color:#8a99ad;margin-bottom:4px;}"
			<< ".sender{color:#6ab3f3;font-weight:600;margin-right:8px;}"
			<< ".media{display:inline-block;padding:1px 6px;border-radius:6px;background:#243244;"
			<< "color:#8ec5fc;font-size:11px;margin-left:6px;}"
			<< ".text{white-space:pre-wrap;word-break:break-word;}</style></head><body>"
			<< "<h1>" << job.peerTitle.toHtmlEscaped() << "</h1>";
		for (auto it = job.entries.rbegin(); it != job.entries.rend(); ++it) {
			const auto dt = QDateTime::fromSecsSinceEpoch(it->date)
				.toString(u"yyyy-MM-dd HH:mm:ss"_q);
			tsOut << "<div class=\"msg\"><div class=\"meta\">"
				<< "<span class=\"sender\">" << it->sender.toHtmlEscaped() << "</span>"
				<< "<span>" << dt << "</span>";
			if (!it->mediaType.isEmpty()) {
				tsOut << "<span class=\"media\">" << it->mediaType.toHtmlEscaped() << "</span>";
			}
			tsOut << "</div><div class=\"text\">"
				<< it->text.toHtmlEscaped() << "</div></div>";
		}
		tsOut << "</body></html>\n";
	} else {
		QJsonArray msgs;
		for (auto it = job.entries.rbegin(); it != job.entries.rend(); ++it) {
			QJsonObject mo;
			mo[u"id"_q] = static_cast<qint64>(it->id);
			mo[u"date"_q] = static_cast<qint64>(it->date);
			mo[u"dateIso"_q] = QDateTime::fromSecsSinceEpoch(it->date)
				.toString(Qt::ISODate);
			mo[u"sender"_q] = it->sender;
			mo[u"text"_q] = it->text;
			if (!it->mediaType.isEmpty()) {
				mo[u"mediaType"_q] = it->mediaType;
			}
			msgs.append(mo);
		}
		QJsonObject root;
		root[u"peerId"_q] = QString::number(job.peerId.value);
		root[u"title"_q] = job.peerTitle;
		root[u"exportedAt"_q] = QDateTime::currentDateTimeUtc().toString(Qt::ISODate);
		root[u"count"_q] = static_cast<int>(job.entries.size());
		root[u"messages"_q] = msgs;
		f.write(QJsonDocument(root).toJson(QJsonDocument::Indented));
	}
	f.close();
	return true;
}

} // namespace

void CoreBridgeController::LoadBoosts(int64_t peerIdRaw) {
	if (!_session || peerIdRaw == 0) {
		return;
	}
	auto *peer = _session->data().peerLoaded(
		PeerId(static_cast<uint64>(peerIdRaw)));
	if (!peer || !peer->isChannel() || !PeerInputValid(peer)) {
		QJsonObject out;
		out[u"peerId"_q] = QString::number(static_cast<qulonglong>(peerIdRaw));
		out[u"error"_q] = (peer && peer->isChannel())
			? u"INVALID_PEER_INPUT"_q
			: u"Boosts are only available for supergroups and channels."_q;
		PostJsonEvent("boosts_state", ToUtf8Json(out));
		return;
	}
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	_session->api().request(MTPpremium_GetBoostsStatus(
		peer->input()
	)).done([this, alive, capturedSession, peer](
			const MTPpremium_BoostsStatus &statusResult) {
		if (!*alive || _session != capturedSession || !_session) return;
		const auto &sd = statusResult.data();
		const int level = sd.vlevel().v;
		const int boosts = sd.vboosts().v;
		const int currentLevelBoosts = sd.vcurrent_level_boosts().v;
		const int nextLevelBoosts = sd.vnext_level_boosts().value_or_empty();
		const QString boostUrl = qs(sd.vboost_url());
		const int mySlotsCount = sd.vmy_boost_slots()
			? static_cast<int>(sd.vmy_boost_slots()->v.size())
			: 0;

		const auto peerId = peer->id;
		const auto peerTitle = peer->name();
		const auto emitBoostsState = [this, alive, capturedSession, peerId,
				peerTitle, level, boosts, currentLevelBoosts, nextLevelBoosts,
				boostUrl, mySlotsCount](
				QJsonArray slotsArr,
				QJsonArray boostersArr) {
			if (!*alive || _session != capturedSession || !_session) return;
			QJsonObject out;
			out[u"peerId"_q] = QString::number(peerId.value);
			out[u"peerTitle"_q] = peerTitle;
			out[u"level"_q] = level;
			out[u"boosts"_q] = boosts;
			out[u"currentLevelBoosts"_q] = currentLevelBoosts;
			out[u"nextLevelBoosts"_q] = nextLevelBoosts;
			out[u"myBoostsHere"_q] = mySlotsCount;
			out[u"boostUrl"_q] = boostUrl;
			out[u"slots"_q] = slotsArr;
			out[u"boosters"_q] = boostersArr;
			PostJsonEvent("boosts_state", ToUtf8Json(out));
		};
		const auto fetchBoostersAndEmit = [this, alive, capturedSession, peerId,
				emitBoostsState](QJsonArray slotsArr) {
			if (!*alive || _session != capturedSession || !_session) return;
			auto *loadedPeer = capturedSession->data().peerLoaded(peerId);
			if (!loadedPeer || !loadedPeer->isChannel() || !PeerInputValid(loadedPeer)) {
				emitBoostsState(slotsArr, QJsonArray());
				return;
			}
			capturedSession->api().request(MTPpremium_GetBoostsList(
				MTP_flags(0),
				loadedPeer->input(),
				MTP_string(""),
				MTP_int(30)
			)).done([this, alive, capturedSession, emitBoostsState, slotsArr](
					const MTPpremium_BoostsList &listResult) {
				if (!*alive || _session != capturedSession || !_session) return;
				const auto &ld = listResult.data();
				capturedSession->data().processUsers(ld.vusers());
				QJsonArray boostersArr;
				for (const auto &boost : ld.vboosts().v) {
					const auto &b = boost.data();
					const auto uid = UserId(b.vuser_id().value_or_empty());
					QString name;
					if (uid) {
						if (auto *u = capturedSession->data().userLoaded(uid)) {
							name = u->name();
						}
					}
					QJsonObject bo;
					bo[u"userId"_q] = QString::number(
						static_cast<qulonglong>(uid ? peerFromUser(uid).value : 0));
					bo[u"name"_q] = name;
					bo[u"date"_q] = static_cast<qint64>(b.vdate().v);
					bo[u"expires"_q] = static_cast<qint64>(b.vexpires().v);
					bo[u"multiplier"_q] = b.vmultiplier().value_or_empty();
					bo[u"isGift"_q] = b.is_gift();
					bo[u"isGiveaway"_q] = b.is_giveaway();
					bo[u"stars"_q] = static_cast<qint64>(
						b.vstars().value_or_empty());
					boostersArr.append(bo);
				}
				emitBoostsState(slotsArr, boostersArr);
			}).fail([emitBoostsState, slotsArr](const MTP::Error &) {
				emitBoostsState(slotsArr, QJsonArray());
			}).send();
		};

		capturedSession->api().request(MTPpremium_GetMyBoosts(
		)).done([this, alive, capturedSession, peerId, fetchBoostersAndEmit](
				const MTPpremium_MyBoosts &myResult) {
			if (!*alive || _session != capturedSession || !_session) return;
			const auto &md = myResult.data();
			capturedSession->data().processUsers(md.vusers());
			capturedSession->data().processChats(md.vchats());
			const auto now = base::unixtime::now();
			QJsonArray slotsArr;
			for (const auto &my : md.vmy_boosts().v) {
				const auto &b = my.data();
				const auto assignedPeerId = b.vpeer()
					? peerFromMTP(*b.vpeer())
					: PeerId();
				const auto cooldown = b.vcooldown_until_date().value_or(0);
				QString assignedName;
				if (assignedPeerId) {
					if (auto *ap = capturedSession->data().peerLoaded(assignedPeerId)) {
						assignedName = ap->name();
					}
				}
				QJsonObject so;
				so[u"slot"_q] = b.vslot().v;
				so[u"peerId"_q] = QString::number(assignedPeerId.value);
				so[u"peerName"_q] = assignedName;
				so[u"isHere"_q] = (assignedPeerId == peerId);
				so[u"isFree"_q] = (!assignedPeerId && cooldown <= now);
				so[u"expires"_q] = static_cast<qint64>(b.vexpires().v);
				so[u"cooldownUntil"_q] = static_cast<qint64>(cooldown);
				slotsArr.append(so);
			}
			fetchBoostersAndEmit(slotsArr);
		}).fail([fetchBoostersAndEmit](const MTP::Error &) {
			fetchBoostersAndEmit(QJsonArray());
		}).send();
	}).fail([this, alive, capturedSession, peerIdRaw](const MTP::Error &error) {
		if (!*alive || _session != capturedSession || !_session) return;
		QJsonObject out;
		out[u"peerId"_q] = QString::number(static_cast<qulonglong>(peerIdRaw));
		out[u"error"_q] = error.type();
		PostJsonEvent("boosts_state", ToUtf8Json(out));
	}).send();
}

void CoreBridgeController::ApplyBoost(
		int64_t peerIdRaw,
		const std::string &slotsJsonUtf8) {
	if (!_session || peerIdRaw == 0) {
		return;
	}
	auto *peer = _session->data().peerLoaded(
		PeerId(static_cast<uint64>(peerIdRaw)));
	if (!peer || !peer->isChannel() || !PeerInputValid(peer)) {
		QJsonObject out;
		out[u"peerId"_q] = QString::number(static_cast<qulonglong>(peerIdRaw));
		out[u"error"_q] = (peer && peer->isChannel())
			? u"INVALID_PEER_INPUT"_q
			: u"Boosts are only available for supergroups and channels."_q;
		PostJsonEvent("boosts_state", ToUtf8Json(out));
		return;
	}
	const auto doc = QJsonDocument::fromJson(
		QByteArray::fromStdString(slotsJsonUtf8));
	QVector<MTPint> mtpSlots;
	if (doc.isArray()) {
		for (const auto &v : doc.array()) {
			if (v.isDouble()) {
				mtpSlots.push_back(MTP_int(v.toInt()));
			}
		}
	}
	if (mtpSlots.isEmpty()) {
		return;
	}
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	_session->api().request(MTPpremium_ApplyBoost(
		MTP_flags(MTPpremium_ApplyBoost::Flag::f_slots),
		MTP_vector<MTPint>(std::move(mtpSlots)),
		peer->input()
	)).done([this, alive, capturedSession, peerIdRaw](const MTPpremium_MyBoosts &) {
		if (!*alive || _session != capturedSession || !_session) return;
		QJsonObject res;
		res[u"ok"_q] = true;
		res[u"action"_q] = u"apply_boost"_q;
		PostJsonEvent("wave5_action_result", ToUtf8Json(res));
		LoadBoosts(peerIdRaw);
	}).fail([this, alive, capturedSession](const MTP::Error &error) {
		if (!*alive || _session != capturedSession || !_session) return;
		QJsonObject res;
		res[u"ok"_q] = false;
		res[u"action"_q] = u"apply_boost"_q;
		res[u"error"_q] = error.type();
		PostJsonEvent("wave5_action_result", ToUtf8Json(res));
	}).send();
}

// ---------------------------------------------------------------------------
// 5B. Tabbed Global Search & Chat Export
// ---------------------------------------------------------------------------

void CoreBridgeController::GlobalSearchTabbed(
		const std::string &tabUtf8,
		const std::string &queryUtf8,
		int32_t offsetRate,
		int64_t offsetPeerIdRaw,
		int64_t offsetId) {
	if (!_session) {
		return;
	}
	const auto query = QString::fromStdString(queryUtf8).trimmed();
	const auto tab = tabUtf8.empty() ? std::string("all") : tabUtf8;
	if (tab == "all" && query.isEmpty()) {
		QJsonObject empty;
		empty[u"tab"_q] = QString::fromStdString(tab);
		empty[u"query"_q] = query;
		empty[u"append"_q] = false;
		empty[u"hasMore"_q] = false;
		empty[u"nextRate"_q] = 0;
		empty[u"nextOffsetPeerId"_q] = u"0"_q;
		empty[u"nextOffsetId"_q] = u"0"_q;
		empty[u"items"_q] = QJsonArray();
		PostJsonEvent("global_search_tabbed_results", ToUtf8Json(empty));
		return;
	}
	const bool isAppend = (offsetId > 0 || offsetRate > 0);
	const auto alive = _aliveToken;
	auto *capturedSession = _session;

	if (tab == "channels" || tab == "apps") {
		if (query.isEmpty()) {
			QJsonObject empty;
			empty[u"tab"_q] = QString::fromStdString(tab);
			empty[u"query"_q] = query;
			empty[u"append"_q] = false;
			empty[u"hasMore"_q] = false;
			empty[u"nextRate"_q] = 0;
			empty[u"nextOffsetPeerId"_q] = u"0"_q;
			empty[u"nextOffsetId"_q] = u"0"_q;
			empty[u"items"_q] = QJsonArray();
			PostJsonEvent("global_search_tabbed_results", ToUtf8Json(empty));
			return;
		}
		const bool wantApps = (tab == "apps");
		auto appendMatchingPeer = [wantApps](
				not_null<PeerData*> peer,
				std::set<uint64> &seen,
				QJsonArray &items) {
			if (!seen.insert(peer->id.value).second) {
				return;
			}
			if (wantApps) {
				auto *user = peer->asUser();
				if (!user || !user->isBot() || !user->botInfo || !user->botInfo->hasMainApp) {
					return;
				}
				QJsonObject item;
				item[u"peerId"_q] = QString::number(peer->id.value);
				item[u"peerTitle"_q] = user->name();
				const auto uname = user->username();
				item[u"senderName"_q] = uname.isEmpty() ? QString() : (u"@"_q + uname);
				item[u"colorIndex"_q] = static_cast<int>(peer->colorIndex());
				item[u"initials"_q] = PeerInitials(user->name());
				item[u"hasAvatar"_q] = user->hasUserpic();
				item[u"msgId"_q] = u"0"_q;
				item[u"date"_q] = 0;
				item[u"text"_q] = user->about().left(140);
				item[u"mediaType"_q] = u"app"_q;
				items.append(item);
			} else {
				auto *ch = peer->asChannel();
				if (!ch || ch->isMegagroup()) {
					return;
				}
				QJsonObject item;
				item[u"peerId"_q] = QString::number(peer->id.value);
				item[u"peerTitle"_q] = ch->name();
				const auto uname = ch->username();
				const int members = ch->membersCount();
				QString sub = uname.isEmpty() ? QString() : (u"@"_q + uname);
				if (members > 0) {
					const QString memStr = QLocale(QLocale::English)
						.toString(members)
						.replace(QLatin1Char(','), QLatin1Char(' '));
					sub = sub.isEmpty()
						? QStringLiteral("%1 subscribers").arg(memStr)
						: QStringLiteral("%1 · %2 subscribers").arg(sub, memStr);
				}
				item[u"senderName"_q] = sub;
				item[u"colorIndex"_q] = static_cast<int>(peer->colorIndex());
				item[u"initials"_q] = PeerInitials(ch->name());
				item[u"hasAvatar"_q] = ch->hasUserpic();
				item[u"msgId"_q] = u"0"_q;
				item[u"date"_q] = members;
				item[u"text"_q] = ch->about().left(140);
				item[u"isForum"_q] = ch->isForum();
				item[u"mediaType"_q] = u"channel"_q;
				items.append(item);
			}
		};

		_session->api().request(MTPcontacts_Search(
			MTP_flags(0),
			MTP_string(query),
			MTP_int(40)
		)).done([alive, capturedSession, this, tab, query, appendMatchingPeer](
				const MTPcontacts_Found &result) {
			if (!*alive || _session != capturedSession || !_session) return;
			const auto &data = result.data();
			capturedSession->data().processUsers(data.vusers());
			capturedSession->data().processChats(data.vchats());
			std::set<uint64> seen;
			QJsonArray items;
			for (const auto &row : capturedSession->data().chatsList()->indexed()->all()) {
				if (auto *h = row->history()) {
					const auto peer = h->peer;
					if (peer->name().contains(query, Qt::CaseInsensitive)
							|| peer->username().contains(query, Qt::CaseInsensitive)) {
						appendMatchingPeer(peer, seen, items);
					}
				}
			}
			for (const auto &mtpPeer : data.vmy_results().v) {
				if (auto *p = capturedSession->data().peerLoaded(peerFromMTP(mtpPeer))) {
					appendMatchingPeer(p, seen, items);
				}
			}
			for (const auto &mtpPeer : data.vresults().v) {
				if (auto *p = capturedSession->data().peerLoaded(peerFromMTP(mtpPeer))) {
					appendMatchingPeer(p, seen, items);
				}
			}
			QJsonObject out;
			out[u"tab"_q] = QString::fromStdString(tab);
			out[u"query"_q] = query;
			out[u"append"_q] = false;
			out[u"hasMore"_q] = false;
			out[u"nextRate"_q] = 0;
			out[u"nextOffsetPeerId"_q] = u"0"_q;
			out[u"nextOffsetId"_q] = u"0"_q;
			out[u"items"_q] = items;
			PostJsonEvent("global_search_tabbed_results", ToUtf8Json(out));
		}).fail([this, alive, capturedSession, tab, query](const MTP::Error &error) {
			if (!*alive || _session != capturedSession || !_session) return;
			QJsonObject out;
			out[u"tab"_q] = QString::fromStdString(tab);
			out[u"query"_q] = query;
			out[u"append"_q] = false;
			out[u"hasMore"_q] = false;
			out[u"items"_q] = QJsonArray();
			out[u"error"_q] = error.type();
			PostJsonEvent("global_search_tabbed_results", ToUtf8Json(out));
		}).send();
		return;
	}

	MTPInputPeer offsetPeer = MTP_inputPeerEmpty();
	if (offsetPeerIdRaw != 0) {
		if (auto *op = _session->data().peerLoaded(
				PeerId(static_cast<uint64>(offsetPeerIdRaw)));
				PeerInputValid(op)) {
			offsetPeer = op->input();
		}
	}

	const auto onMessagesDone = [this, alive, capturedSession, tab, query, isAppend](
			const MTPmessages_Messages &result) {
		if (!*alive || _session != capturedSession || !_session) return;
		const QVector<MTPMessage> *msgs = nullptr;
		int32_t nextRate = 0;
		bool hasMore = false;
		result.match([&](const MTPDmessages_messages &d) {
			capturedSession->data().processUsers(d.vusers());
			capturedSession->data().processChats(d.vchats());
			msgs = &d.vmessages().v;
		}, [&](const MTPDmessages_messagesSlice &d) {
			capturedSession->data().processUsers(d.vusers());
			capturedSession->data().processChats(d.vchats());
			msgs = &d.vmessages().v;
			nextRate = d.vnext_rate().value_or_empty();
			hasMore = (d.vmessages().v.size() >= 40);
		}, [&](const MTPDmessages_channelMessages &d) {
			capturedSession->data().processUsers(d.vusers());
			capturedSession->data().processChats(d.vchats());
			msgs = &d.vmessages().v;
			hasMore = (d.vmessages().v.size() >= 40);
		}, [](const MTPDmessages_messagesNotModified &) {});

		QJsonArray items;
		PeerId lastPeerId;
		int64_t lastMsgId = 0;
		if (msgs) {
			for (const auto &tlMsg : *msgs) {
				tlMsg.match([&](const MTPDmessage &m) {
					const auto peerId = peerFromMTP(m.vpeer_id());
					const auto fromId = m.vfrom_id()
						? peerFromMTP(*m.vfrom_id())
						: peerId;
					auto *chatPeer = capturedSession->data().peerLoaded(peerId);
					auto *fromPeer = capturedSession->data().peerLoaded(fromId);
					const auto msgId = static_cast<int64_t>(m.vid().v);
					lastPeerId = peerId;
					lastMsgId = msgId;

					QString mediaType;
					if (const auto media = m.vmedia()) {
						mediaType = ExportMediaLabel(*media);
					}
					QJsonObject item;
					item[u"peerId"_q] = QString::number(peerId.value);
					item[u"peerTitle"_q] = chatPeer ? chatPeer->name() : u"Chat"_q;
					item[u"isForum"_q] = chatPeer ? chatPeer->isForum() : false;
					item[u"senderName"_q] = fromPeer ? fromPeer->name() : QString();
					item[u"colorIndex"_q] = chatPeer ? static_cast<int>(chatPeer->colorIndex()) : 0;
					item[u"initials"_q] = chatPeer ? PeerInitials(chatPeer->name()) : u"?"_q;
					item[u"hasAvatar"_q] = chatPeer ? chatPeer->hasUserpic() : false;
					item[u"msgId"_q] = QString::number(msgId);
					item[u"date"_q] = static_cast<qint64>(m.vdate().v);
					item[u"text"_q] = qs(m.vmessage());
					item[u"mediaType"_q] = mediaType;
					items.append(item);
				}, [](const auto &) {});
			}
		}

		QJsonObject out;
		out[u"tab"_q] = QString::fromStdString(tab);
		out[u"query"_q] = query;
		out[u"append"_q] = isAppend;
		out[u"hasMore"_q] = hasMore && lastMsgId > 0;
		out[u"nextRate"_q] = nextRate;
		out[u"nextOffsetPeerId"_q] = QString::number(lastPeerId.value);
		out[u"nextOffsetId"_q] = QString::number(lastMsgId);
		out[u"items"_q] = items;
		PostJsonEvent("global_search_tabbed_results", ToUtf8Json(out));
	};
	const auto onMessagesFail = [this, alive, capturedSession, tab, query, isAppend](
			const MTP::Error &error) {
		if (!*alive || _session != capturedSession || !_session) return;
		QJsonObject out;
		out[u"tab"_q] = QString::fromStdString(tab);
		out[u"query"_q] = query;
		out[u"append"_q] = isAppend;
		out[u"hasMore"_q] = false;
		out[u"items"_q] = QJsonArray();
		out[u"error"_q] = error.type();
		PostJsonEvent("global_search_tabbed_results", ToUtf8Json(out));
	};

	if (tab == "posts") {
		if (query.isEmpty()) {
			QJsonObject empty;
			empty[u"tab"_q] = u"posts"_q;
			empty[u"query"_q] = query;
			empty[u"append"_q] = false;
			empty[u"hasMore"_q] = false;
			empty[u"nextRate"_q] = 0;
			empty[u"nextOffsetPeerId"_q] = u"0"_q;
			empty[u"nextOffsetId"_q] = u"0"_q;
			empty[u"items"_q] = QJsonArray();
			PostJsonEvent("global_search_tabbed_results", ToUtf8Json(empty));
			return;
		}
		using Flag = MTPchannels_SearchPosts::Flag;
		_session->api().request(MTPchannels_SearchPosts(
			MTP_flags(Flag::f_query),
			MTP_string(),
			MTP_string(query),
			MTP_int(offsetRate),
			offsetPeer,
			MTP_int(offsetId),
			MTP_int(40),
			MTP_long(0)
		)).done(onMessagesDone).fail(onMessagesFail).send();
		return;
	}

	_session->api().request(MTPmessages_SearchGlobal(
		MTP_flags(MTPmessages_SearchGlobal::Flags(0)), // Omit f_folder_id to search all chats including archive.
		MTP_int(0),
		MTPInputChannel(),
		MTP_string(query),
		SearchFilterFromTab(tab),
		MTP_int(0),
		MTP_int(0),
		MTP_int(offsetRate),
		offsetPeer,
		MTP_int(offsetId),
		MTP_int(40)
	)).done(onMessagesDone).fail(onMessagesFail).send();
}

void CoreBridgeController::CancelExportChat() {
	_exportCancel = true;
	_exportActive = false;
	_exportGen++;
	_exportTimer.cancel();
	_exportTimer.setCallback(nullptr);
	QJsonObject out;
	out[u"state"_q] = u"cancelled"_q;
	out[u"fetched"_q] = 0;
	out[u"total"_q] = 0;
	out[u"path"_q] = QString();
	PostJsonEvent("chat_export_progress", ToUtf8Json(out));
}

void CoreBridgeController::ExportChat(
		int64_t peerIdRaw,
		const std::string &formatUtf8,
		int32_t limit) {
	if (!_session || peerIdRaw == 0) {
		return;
	}
	auto *peer = _session->data().peerLoaded(
		PeerId(static_cast<uint64>(peerIdRaw)));
	if (!peer) {
		return;
	}
	_exportTimer.cancel();
	_exportTimer.setCallback(nullptr);
	_exportCancel = false;
	_exportActive = true;
	const uint64_t gen = ++_exportGen;

	auto job = std::make_shared<ExportJobState>();
	job->peerId = peer->id;
	job->peerTitle = peer->name();
	job->format = (formatUtf8 == "html") ? u"html"_q : u"json"_q;
	job->limit = std::clamp(limit > 0 ? limit : 500, 1, 20000);

	const auto alive = _aliveToken;
	auto *capturedSession = _session;

	auto stepFn = std::make_shared<std::function<void()>>();
	const auto finish = [this, alive, capturedSession, gen, job](
			const QString &state,
			const QString &path,
			const QString &err) {
		if (!*alive || _session != capturedSession || _exportGen != gen) {
			return;
		}
		_exportActive = false;
		QJsonObject out;
		out[u"peerId"_q] = QString::number(job->peerId.value);
		out[u"state"_q] = state;
		out[u"fetched"_q] = static_cast<int>(job->entries.size());
		out[u"total"_q] = std::max(job->totalEstimate, static_cast<int>(job->entries.size()));
		out[u"path"_q] = path;
		if (!err.isEmpty()) out[u"error"_q] = err;
		PostJsonEvent("chat_export_progress", ToUtf8Json(out));
	};

	*stepFn = [this, alive, capturedSession, gen, job, peer, finish,
			weakStep = std::weak_ptr<std::function<void()>>(stepFn)]() {
		if (!*alive || _session != capturedSession || !_session
				|| _exportGen != gen || _exportCancel) {
			return;
		}
		const auto stepPtr = weakStep.lock();
		if (!stepPtr) {
			return;
		}
		auto *loadedPeer = capturedSession->data().peerLoaded(job->peerId);
		if (!PeerInputValid(loadedPeer)) {
			finish(u"error"_q, QString(), u"INVALID_PEER_INPUT"_q);
			return;
		}
		const int remaining = job->limit - static_cast<int>(job->entries.size());
		if (remaining <= 0) {
			QString outPath, err;
			const bool ok = WriteExportFile(*job, outPath, err);
			finish(ok ? u"done"_q : u"error"_q, ok ? outPath : QString(), err);
			return;
		}
		const int batchSize = std::min(100, remaining);
		capturedSession->api().request(MTPmessages_GetHistory(
			loadedPeer->input(),
			MTP_int(job->offsetId),
			MTP_int(0),
			MTP_int(0),
			MTP_int(batchSize),
			MTP_int(0),
			MTP_int(0),
			MTP_long(0)
		)).done([this, alive, capturedSession, gen, job, stepPtr, finish](
				const MTPmessages_Messages &result) {
			if (!*alive || _session != capturedSession || !_session
					|| _exportGen != gen || _exportCancel) {
				return;
			}
			const QVector<MTPMessage> *msgs = nullptr;
			result.match([&](const MTPDmessages_messages &d) {
				capturedSession->data().processUsers(d.vusers());
				capturedSession->data().processChats(d.vchats());
				msgs = &d.vmessages().v;
				job->totalEstimate = std::min(job->limit, static_cast<int>(d.vmessages().v.size()));
			}, [&](const MTPDmessages_messagesSlice &d) {
				capturedSession->data().processUsers(d.vusers());
				capturedSession->data().processChats(d.vchats());
				msgs = &d.vmessages().v;
				job->totalEstimate = std::min(job->limit, d.vcount().v);
			}, [&](const MTPDmessages_channelMessages &d) {
				capturedSession->data().processUsers(d.vusers());
				capturedSession->data().processChats(d.vchats());
				msgs = &d.vmessages().v;
				job->totalEstimate = std::min(job->limit, d.vcount().v);
			}, [](const MTPDmessages_messagesNotModified &) {});

			int32_t minId = job->offsetId;
			if (msgs) {
				for (const auto &tlMsg : *msgs) {
					tlMsg.match([&](const MTPDmessage &m) {
						const int32_t id = m.vid().v;
						if (minId == 0 || id < minId) {
							minId = id;
						}
						ExportEntry e;
						e.id = id;
						e.date = static_cast<int64_t>(m.vdate().v);
						const auto fromId = m.vfrom_id()
							? peerFromMTP(*m.vfrom_id())
							: job->peerId;
						if (auto *fp = capturedSession->data().peerLoaded(fromId)) {
							e.sender = fp->name();
						} else {
							e.sender = job->peerTitle;
						}
						e.text = qs(m.vmessage());
						if (const auto media = m.vmedia()) {
							e.mediaType = ExportMediaLabel(*media);
						}
						job->entries.push_back(std::move(e));
					}, [&](const MTPDmessageService &ms) {
						const int32_t id = ms.vid().v;
						if (minId == 0 || id < minId) {
							minId = id;
						}
					}, [](const MTPDmessageEmpty &) {});
				}
			}

			QJsonObject prog;
			prog[u"peerId"_q] = QString::number(job->peerId.value);
			prog[u"state"_q] = u"running"_q;
			prog[u"fetched"_q] = static_cast<int>(job->entries.size());
			prog[u"total"_q] = std::max(job->totalEstimate, static_cast<int>(job->entries.size()));
			prog[u"path"_q] = QString();
			PostJsonEvent("chat_export_progress", ToUtf8Json(prog));

			if (!msgs || msgs->isEmpty() || minId == job->offsetId
					|| static_cast<int>(job->entries.size()) >= job->limit) {
				QString outPath, err;
				const bool ok = WriteExportFile(*job, outPath, err);
				finish(ok ? u"done"_q : u"error"_q, ok ? outPath : QString(), err);
				return;
			}
			job->offsetId = minId;
			_exportTimer.setCallback([stepPtr] { (*stepPtr)(); });
			_exportTimer.callOnce(120);
		}).fail([this, alive, capturedSession, gen, stepPtr, finish](const MTP::Error &error) {
			if (!*alive || _session != capturedSession || !_session
					|| _exportGen != gen || _exportCancel) {
				return;
			}
			const int waitSecs = ParseFloodWaitSeconds(error.type());
			if (waitSecs > 0) {
				_exportTimer.setCallback([stepPtr] { (*stepPtr)(); });
				_exportTimer.callOnce(waitSecs * 1000);
				return;
			}
			finish(u"error"_q, QString(), error.type());
		}).send();
	};

	QJsonObject started;
	started[u"peerId"_q] = QString::number(job->peerId.value);
	started[u"state"_q] = u"running"_q;
	started[u"fetched"_q] = 0;
	started[u"total"_q] = job->limit;
	started[u"path"_q] = QString();
	PostJsonEvent("chat_export_progress", ToUtf8Json(started));
	(*stepFn)();
}


} // namespace FlutterBridge::detail
