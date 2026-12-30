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

QString IvBlockKindString(Iv::RichPage::BlockKind kind) {
	using Kind = Iv::RichPage::BlockKind;
	switch (kind) {
	case Kind::Unsupported: return u"unsupported"_q;
	case Kind::Heading: return u"heading"_q;
	case Kind::Paragraph: return u"paragraph"_q;
	case Kind::Footer: return u"footer"_q;
	case Kind::Thinking: return u"thinking"_q;
	case Kind::AuthorDate: return u"author_date"_q;
	case Kind::Code: return u"code"_q;
	case Kind::Divider: return u"divider"_q;
	case Kind::Anchor: return u"anchor"_q;
	case Kind::ButtonRow: return u"button_row"_q;
	case Kind::List: return u"list"_q;
	case Kind::Quote: return u"quote"_q;
	case Kind::Photo: return u"photo"_q;
	case Kind::Video: return u"video"_q;
	case Kind::Embed: return u"embed"_q;
	case Kind::EmbedPost: return u"embed_post"_q;
	case Kind::GroupedMedia: return u"grouped_media"_q;
	case Kind::Channel: return u"channel"_q;
	case Kind::Audio: return u"audio"_q;
	case Kind::File: return u"file"_q;
	case Kind::Math: return u"math"_q;
	case Kind::Table: return u"table"_q;
	case Kind::Details: return u"details"_q;
	case Kind::RelatedArticles: return u"related_articles"_q;
	case Kind::Map: return u"map"_q;
	}
	return u"unsupported"_q;
}

QJsonArray SerializeRichEntities(const EntitiesInText &entities) {
	QJsonArray arr;
	for (const auto &entity : entities) {
		const auto typeStr = EntityTypeString(entity.type());
		if (typeStr.isEmpty()) {
			continue;
		}
		QJsonObject e;
		e[u"type"_q] = typeStr;
		e[u"offset"_q] = entity.offset();
		e[u"length"_q] = entity.length();
		if (!entity.data().isEmpty()) {
			e[u"data"_q] = entity.data();
		}
		arr.append(e);
	}
	return arr;
}

QJsonObject SerializeIvBlock(
		CoreBridgeController &ctrl,
		const Iv::RichPage::Block &block,
		int depth) {
	QJsonObject obj;
	obj[u"kind"_q] = IvBlockKindString(block.kind);
	if (!block.text.text.text.isEmpty()) {
		obj[u"text"_q] = block.text.text.text;
		const auto ents = SerializeRichEntities(block.text.text.entities);
		if (!ents.isEmpty()) {
			obj[u"entities"_q] = ents;
		}
	}
	if (!block.caption.text.text.isEmpty()) {
		obj[u"caption"_q] = block.caption.text.text;
		const auto capEnts = SerializeRichEntities(block.caption.text.entities);
		if (!capEnts.isEmpty()) {
			obj[u"captionEntities"_q] = capEnts;
		}
	}
	const auto anchor = !block.anchorId.isEmpty()
		? block.anchorId
		: block.text.anchorId;
	if (!anchor.isEmpty()) {
		obj[u"anchor"_q] = anchor;
	}
	if (block.headingLevel > 0) {
		obj[u"headingLevel"_q] = block.headingLevel;
	}
	if (!block.language.isEmpty()) {
		obj[u"language"_q] = block.language;
	}
	if (!block.formula.isEmpty()) {
		obj[u"formula"_q] = block.formula;
	}
	if (!block.url.isEmpty()) {
		obj[u"url"_q] = block.url;
	}
	if (!block.html.isEmpty()) {
		obj[u"html"_q] = QString::fromUtf8(block.html);
	}
	if (!block.author.isEmpty()) {
		obj[u"author"_q] = block.author;
	}
	if (!block.username.isEmpty()) {
		obj[u"username"_q] = block.username;
	}
	if (!block.channelTitle.isEmpty()) {
		obj[u"channelTitle"_q] = block.channelTitle;
	}
	if (!block.audioTitle.isEmpty()) {
		obj[u"audioTitle"_q] = block.audioTitle;
	}
	if (!block.audioPerformer.isEmpty()) {
		obj[u"audioPerformer"_q] = block.audioPerformer;
	}
	if (block.audioDuration > 0) {
		obj[u"audioDuration"_q] = block.audioDuration;
	}
	if (!block.fileName.isEmpty()) {
		obj[u"fileName"_q] = block.fileName;
	}
	if (block.date > 0) {
		obj[u"date"_q] = static_cast<qint64>(block.date);
	}
	if (block.width > 0) {
		obj[u"width"_q] = block.width;
	}
	if (block.height > 0) {
		obj[u"height"_q] = block.height;
	}
	if (block.photo) {
		obj[u"photoId"_q] = QString::number(static_cast<qulonglong>(block.photo->id));
	} else if (block.photoId != 0) {
		obj[u"photoId"_q] = QString::number(static_cast<qulonglong>(block.photoId));
	}
	if (block.document) {
		ctrl.RegisterDoc(block.document);
		obj[u"docId"_q] = QString::number(static_cast<qulonglong>(block.document->id));
	} else if (block.documentId != 0) {
		obj[u"docId"_q] = QString::number(static_cast<qulonglong>(block.documentId));
	}
	if (block.channelId != 0) {
		obj[u"channelId"_q] = QString::number(static_cast<qulonglong>(block.channelId));
	}
	if (block.kind == Iv::RichPage::BlockKind::Details) {
		obj[u"open"_q] = block.open;
	}
	if (block.kind == Iv::RichPage::BlockKind::List) {
		obj[u"ordered"_q] = (block.listKind == Iv::RichPage::ListKind::Ordered);
	}
	if (block.kind == Iv::RichPage::BlockKind::Map) {
		obj[u"latitude"_q] = block.latitude;
		obj[u"longitude"_q] = block.longitude;
		obj[u"zoom"_q] = block.zoom;
	}
	if (block.spoiler) {
		obj[u"spoiler"_q] = true;
	}
	if (block.autoplay) {
		obj[u"autoplay"_q] = true;
	}
	if (block.loop) {
		obj[u"loop"_q] = true;
	}
	if (depth < 16 && !block.blocks.empty()) {
		QJsonArray sub;
		for (const auto &child : block.blocks) {
			sub.append(SerializeIvBlock(ctrl, child, depth + 1));
		}
		obj[u"subBlocks"_q] = sub;
	}
	if (depth < 16 && !block.listItems.empty()) {
		QJsonArray listArr;
		for (const auto &li : block.listItems) {
			QJsonObject lo;
			lo[u"text"_q] = li.text.text.text;
			const auto ents = SerializeRichEntities(li.text.text.entities);
			if (!ents.isEmpty()) {
				lo[u"entities"_q] = ents;
			}
			if (!li.anchorId.isEmpty()) {
				lo[u"anchor"_q] = li.anchorId;
			}
			if (li.number.hasRawText()) {
				lo[u"number"_q] = li.number.rawText();
			}
			if (li.taskState == Iv::RichPage::TaskState::Checked) {
				lo[u"checked"_q] = true;
			} else if (li.taskState == Iv::RichPage::TaskState::Unchecked) {
				lo[u"checked"_q] = false;
			}
			if (!li.blocks.empty()) {
				QJsonArray sub;
				for (const auto &child : li.blocks) {
					sub.append(SerializeIvBlock(ctrl, child, depth + 1));
				}
				lo[u"subBlocks"_q] = sub;
			}
			listArr.append(lo);
		}
		obj[u"listItems"_q] = listArr;
	}
	if (!block.tableRows.empty()) {
		QJsonArray rowsArr;
		for (const auto &row : block.tableRows) {
			QJsonArray cellsArr;
			for (const auto &cell : row.cells) {
				QJsonObject co;
				co[u"text"_q] = cell.text.text.text;
				const auto ents = SerializeRichEntities(cell.text.text.entities);
				if (!ents.isEmpty()) {
					co[u"entities"_q] = ents;
				}
				co[u"header"_q] = cell.header;
				if (cell.colspan != 1) {
					co[u"colspan"_q] = cell.colspan;
				}
				if (cell.rowspan != 1) {
					co[u"rowspan"_q] = cell.rowspan;
				}
				cellsArr.append(co);
			}
			rowsArr.append(cellsArr);
		}
		obj[u"rows"_q] = rowsArr;
	}
	if (!block.mediaItems.empty()) {
		QJsonArray mediaArr;
		for (const auto &mi : block.mediaItems) {
			QJsonObject mo;
			mo[u"kind"_q] = IvBlockKindString(mi.kind);
			if (mi.photo) {
				mo[u"photoId"_q] = QString::number(static_cast<qulonglong>(mi.photo->id));
			} else if (mi.photoId != 0) {
				mo[u"photoId"_q] = QString::number(static_cast<qulonglong>(mi.photoId));
			}
			if (mi.document) {
				ctrl.RegisterDoc(mi.document);
				mo[u"docId"_q] = QString::number(static_cast<qulonglong>(mi.document->id));
			} else if (mi.documentId != 0) {
				mo[u"docId"_q] = QString::number(static_cast<qulonglong>(mi.documentId));
			}
			mo[u"width"_q] = mi.width;
			mo[u"height"_q] = mi.height;
			if (mi.spoiler) mo[u"spoiler"_q] = true;
			if (mi.autoplay) mo[u"autoplay"_q] = true;
			if (mi.loop) mo[u"loop"_q] = true;
			mediaArr.append(mo);
		}
		obj[u"mediaItems"_q] = mediaArr;
	}
	if (!block.relatedArticles.empty()) {
		QJsonArray relArr;
		for (const auto &art : block.relatedArticles) {
			QJsonObject ao;
			ao[u"url"_q] = art.url;
			ao[u"title"_q] = art.title;
			ao[u"description"_q] = art.description;
			ao[u"author"_q] = art.author;
			if (art.publishedDate > 0) {
				ao[u"publishedDate"_q] = static_cast<qint64>(art.publishedDate);
			}
			if (art.photo) {
				ao[u"photoId"_q] = QString::number(static_cast<qulonglong>(art.photo->id));
			} else if (art.photoId != 0) {
				ao[u"photoId"_q] = QString::number(static_cast<qulonglong>(art.photoId));
			}
			relArr.append(ao);
		}
		obj[u"articles"_q] = relArr;
	}
	if (!block.buttons.empty()) {
		QJsonArray btnArr;
		for (const auto &btn : block.buttons) {
			QJsonObject bo;
			bo[u"text"_q] = !btn.text.text.text.isEmpty()
				? btn.text.text.text
				: btn.button.text;
			if (!btn.button.data.isEmpty()) {
				bo[u"data"_q] = QString::fromUtf8(btn.button.data);
			}
			btnArr.append(bo);
		}
		obj[u"buttons"_q] = btnArr;
	}
	return obj;
}

void EmitInstantViewFromRichPage(
		CoreBridgeController &ctrl,
		const QString &url,
		const QString &siteName,
		const QString &title,
		int32_t hash,
		const Iv::RichPage &page) {
	QJsonArray blocks;
	for (const auto &b : page.blocks) {
		blocks.append(SerializeIvBlock(ctrl, b, 0));
	}
	QJsonObject out;
	out[u"ok"_q] = true;
	out[u"url"_q] = page.url.isEmpty() ? url : page.url;
	out[u"siteName"_q] = siteName;
	out[u"title"_q] = title;
	out[u"hash"_q] = static_cast<qint64>(hash);
	out[u"rtl"_q] = page.rtl;
	out[u"views"_q] = page.views;
	out[u"partial"_q] = page.part;
	out[u"blocks"_q] = blocks;
	PostJsonEvent("instant_view", ToUtf8Json(out));
}

QString ExportStepString(Export::ProcessingState::Step step) {
	using Step = Export::ProcessingState::Step;
	switch (step) {
	case Step::Initializing: return u"initializing"_q;
	case Step::DialogsList: return u"dialogs_list"_q;
	case Step::PersonalInfo: return u"personal_info"_q;
	case Step::Userpics: return u"userpics"_q;
	case Step::Stories: return u"stories"_q;
	case Step::ProfileMusic: return u"profile_music"_q;
	case Step::Contacts: return u"contacts"_q;
	case Step::Sessions: return u"sessions"_q;
	case Step::OtherData: return u"other_data"_q;
	case Step::Dialogs: return u"dialogs"_q;
	case Step::Topic: return u"topic"_q;
	}
	return u"initializing"_q;
}

QString ExportEntityString(Export::ProcessingState::EntityType type) {
	using E = Export::ProcessingState::EntityType;
	switch (type) {
	case E::Chat: return u"chat"_q;
	case E::SavedMessages: return u"saved_messages"_q;
	case E::RepliesMessages: return u"replies_messages"_q;
	case E::VerifyCodes: return u"verify_codes"_q;
	case E::Topic: return u"topic"_q;
	case E::Other: return u"other"_q;
	}
	return u"other"_q;
}

void EmitExportControllerState(const Export::State &state) {
	QJsonObject out;
	v::match(state, [&](v::null_t) {
		out[u"state"_q] = u"idle"_q;
	}, [&](const Export::PasswordCheckState &s) {
		out[u"state"_q] = u"password_check"_q;
		out[u"requesting"_q] = s.requesting;
		out[u"hasPassword"_q] = s.hasPassword;
		out[u"checked"_q] = s.checked;
		out[u"hint"_q] = s.hint;
	}, [&](const Export::ProcessingState &s) {
		out[u"state"_q] = u"processing"_q;
		out[u"step"_q] = ExportStepString(s.step);
		out[u"substepsPassed"_q] = s.substepsPassed;
		out[u"substepsNow"_q] = s.substepsNow;
		out[u"substepsTotal"_q] = s.substepsTotal;
		out[u"entityType"_q] = ExportEntityString(s.entityType);
		out[u"entityName"_q] = s.entityName;
		out[u"entityIndex"_q] = s.entityIndex;
		out[u"entityCount"_q] = s.entityCount;
		out[u"itemIndex"_q] = s.itemIndex;
		out[u"itemCount"_q] = s.itemCount;
		out[u"bytesRandomId"_q] = QString::number(
			static_cast<qulonglong>(s.bytesRandomId));
		out[u"bytesName"_q] = s.bytesName;
		out[u"bytesLoaded"_q] = static_cast<qint64>(s.bytesLoaded);
		out[u"bytesCount"_q] = static_cast<qint64>(s.bytesCount);
	}, [&](const Export::ApiErrorState &s) {
		out[u"state"_q] = u"api_error"_q;
		out[u"error"_q] = s.data.type();
	}, [&](const Export::OutputErrorState &s) {
		out[u"state"_q] = u"output_error"_q;
		out[u"path"_q] = s.path;
	}, [&](const Export::CancelledState &) {
		out[u"state"_q] = u"cancelled"_q;
	}, [&](const Export::FinishedState &s) {
		out[u"state"_q] = u"finished"_q;
		out[u"path"_q] = s.path;
		out[u"filesCount"_q] = s.filesCount;
		out[u"bytesCount"_q] = static_cast<qint64>(s.bytesCount);
		out[u"totalBytes"_q] = static_cast<qint64>(s.bytesCount);
	});
	PostJsonEvent("export_progress", ToUtf8Json(out));
}

} // namespace

void CoreBridgeController::LoadInstantView(
		const std::string &urlUtf8,
		int64_t hash) {
	const auto qUrl = QString::fromStdString(urlUtf8).trimmed();
	if (!_session || qUrl.isEmpty()) {
		QJsonObject err;
		err[u"ok"_q] = false;
		err[u"url"_q] = qUrl;
		err[u"error"_q] = u"invalid_url"_q;
		PostJsonEvent("instant_view", ToUtf8Json(err));
		return;
	}
	if (_ivReqId) {
		_session->api().request(base::take(_ivReqId)).cancel();
	}
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	_ivReqId = _session->api().request(MTPmessages_GetWebPage(
		MTP_string(qUrl),
		MTP_int(static_cast<int32>(hash))
	)).done([this, alive, capturedSession, qUrl, hash](
			const MTPmessages_WebPage &result) {
		if (!*alive || _session != capturedSession || !_session) {
			return;
		}
		_ivReqId = 0;
		const auto &data = result.data();
		_session->data().processUsers(data.vusers());
		_session->data().processChats(data.vchats());
		const auto &mtp = data.vwebpage();
		if (mtp.type() == mtpc_webPageNotModified) {
			if (hash != 0) {
				// Re-fetch with hash=0 if the client has no local RichPage cache.
				LoadInstantView(qUrl.toStdString(), 0);
			} else {
				QJsonObject err;
				err[u"ok"_q] = false;
				err[u"url"_q] = qUrl;
				err[u"error"_q] = u"no_instant_view"_q;
				PostJsonEvent("instant_view", ToUtf8Json(err));
			}
			return;
		}
		const auto page = _session->data().processWebpage(mtp);
		std::shared_ptr<const Iv::RichPage> rich;
		QString siteName = page->displayedSiteName();
		QString title = page->title;
		int32_t pageHash = 0;
		if (page->iv && page->iv->richPage()) {
			rich = page->iv->richPage();
			pageHash = page->iv->hash();
			if (!page->iv->name().isEmpty()) {
				siteName = page->iv->name();
			}
		} else if (mtp.type() == mtpc_webPage) {
			const auto &wp = mtp.c_webPage();
			pageHash = wp.vhash().v;
			if (wp.vcached_page()) {
				rich = Iv::ParseRichPage(_session, wp);
			}
		}
		if (!rich) {
			QJsonObject err;
			err[u"ok"_q] = false;
			err[u"url"_q] = qUrl;
			err[u"error"_q] = u"no_instant_view"_q;
			PostJsonEvent("instant_view", ToUtf8Json(err));
			return;
		}
		EmitInstantViewFromRichPage(
			*this,
			qUrl,
			siteName,
			title,
			pageHash,
			*rich);
	}).fail([this, alive, capturedSession, qUrl](const MTP::Error &error) {
		if (!*alive || _session != capturedSession || !_session) {
			return;
		}
		_ivReqId = 0;
		QJsonObject err;
		err[u"ok"_q] = false;
		err[u"url"_q] = qUrl;
		err[u"error"_q] = error.type();
		PostJsonEvent("instant_view", ToUtf8Json(err));
	}).send();
}

void CoreBridgeController::ExportAction(const std::string &jsonUtf8) {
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
	if (action == u"status"_q) {
		if (!_exportController) {
			QJsonObject idle;
			idle[u"state"_q] = u"idle"_q;
			PostJsonEvent("export_progress", ToUtf8Json(idle));
		}
		return;
	}
	if (action == u"reset"_q) {
		_exportLifetime.destroy();
		if (_exportController) {
			_exportController->cancelExportFast();
			_exportController.reset();
		}
		QJsonObject idle;
		idle[u"state"_q] = u"idle"_q;
		PostJsonEvent("export_progress", ToUtf8Json(idle));
		return;
	}
	if (action == u"skip"_q) {
		if (_exportController) {
			uint64 randomId = 0;
			const auto v = o.value(u"bytesRandomId"_q);
			if (v.isString()) {
				randomId = v.toString().toULongLong();
			} else {
				randomId = static_cast<uint64>(v.toInteger());
			}
			_exportController->skipFile(randomId);
		}
		return;
	}
	if (action == u"cancel"_q) {
		if (_exportController) {
			_exportController->cancelExportFast();
		}
		return;
	}
	if (action != u"start"_q) {
		return;
	}

	const bool fullAccount = o.value(u"fullAccount"_q).toBool(false);
	const auto peerIdRaw = o.value(u"peerId"_q).toString().toULongLong();
	auto inputPeer = MTP_inputPeerEmpty();
	if (!fullAccount) {
		if (peerIdRaw != 0) {
			if (auto *peer = _session->data().peerLoaded(PeerId(peerIdRaw));
					PeerInputValid(peer)) {
				inputPeer = peer->input();
			} else {
				QJsonObject err;
				err[u"state"_q] = u"api_error"_q;
				err[u"error"_q] = u"PEER_NOT_FOUND"_q;
				PostJsonEvent("export_progress", ToUtf8Json(err));
				return;
			}
		} else {
			QJsonObject err;
			err[u"state"_q] = u"api_error"_q;
			err[u"error"_q] = u"PEER_NOT_FOUND"_q;
			PostJsonEvent("export_progress", ToUtf8Json(err));
			return;
		}
	}

	Export::Settings settings;
	const auto fmt = o.value(u"format"_q).toString(u"html"_q).toLower();
	if (fmt == u"json"_q) {
		settings.format = Export::Output::Format::Json;
	} else if (fmt == u"both"_q) {
		settings.format = Export::Output::Format::HtmlAndJson;
	} else {
		settings.format = Export::Output::Format::Html;
	}

	const auto path = o.value(u"path"_q).toString().trimmed();
	const auto defaultPath = File::DefaultDownloadPath(_session);
	if (path.isEmpty()) {
		settings.path = defaultPath;
		settings.forceSubPath = true;
	} else {
		settings.path = path;
		settings.forceSubPath = (path == defaultPath);
	}

	const auto typesMask = static_cast<uint32>(o.value(u"typesMask"_q).toInt(0));
	if (typesMask != 0) {
		settings.types = Export::Settings::Types::from_raw(typesMask);
		settings.fullChats = (settings.types
			& (Export::Settings::Type::PersonalChats
				| Export::Settings::Type::BotChats
				| Export::Settings::Type::PrivateGroups
				| Export::Settings::Type::PrivateChannels))
			| Export::Settings::DefaultFullChats();
	} else if (fullAccount) {
		settings.types = Export::Settings::DefaultTypes();
		settings.fullChats = Export::Settings::DefaultFullChats();
	}

	if (o.contains(u"mediaMask"_q)) {
		const auto mediaMask = static_cast<uint32>(
			o.value(u"mediaMask"_q).toInt(0));
		settings.media.types = Export::MediaSettings::Types::from_raw(mediaMask);
	}
	const int limitMb = o.value(u"mediaSizeLimitMb"_q).toInt(8);
	if (limitMb <= 0) {
		settings.media.sizeLimit = int64(4000) * 1024 * 1024;
	} else {
		settings.media.sizeLimit = int64(std::clamp(limitMb, 1, 4000)) * 1024 * 1024;
	}

	settings.singlePeer = inputPeer;
	if (settings.onlySinglePeer()) {
		settings.singlePeerFrom = static_cast<TimeId>(
			std::max<qint64>(0, o.value(u"fromDate"_q).toInteger(0)));
		settings.singlePeerTill = static_cast<TimeId>(
			std::max<qint64>(0, o.value(u"tillDate"_q).toInteger(0)));
	}

	Export::Environment env;
	env.internalLinksDomain = _session->serverConfig().internalLinksDomain;
	env.aboutTelegram = tr::lng_export_about_telegram(tr::now).toUtf8();
	env.aboutContacts = tr::lng_export_about_contacts(tr::now).toUtf8();
	env.aboutFrequent = tr::lng_export_about_frequent(tr::now).toUtf8();
	env.aboutSessions = tr::lng_export_about_sessions(tr::now).toUtf8();
	env.aboutWebSessions = tr::lng_export_about_web_sessions(tr::now).toUtf8();
	env.aboutChats = tr::lng_export_about_chats(tr::now).toUtf8();
	env.aboutLeftChats = tr::lng_export_about_left_chats(tr::now).toUtf8();

	_exportLifetime.destroy();
	if (_exportController) {
		_exportController->cancelExportFast();
		_exportController.reset();
	}
	_exportController = std::make_unique<Export::Controller>(
		QPointer<MTP::Instance>(&_session->account().mtp()),
		inputPeer);
	_exportController->state(
	) | rpl::on_next([](const Export::State &state) {
		EmitExportControllerState(state);
	}, _exportLifetime);
	_exportController->startExport(settings, env);
}

void CoreBridgeController::PasteClipboardRich() {
	FlutterBridge::HostPasteClipboardRich();
}

void CoreBridgeController::PickSavePath(
		int64_t requestId,
		const std::string &suggestedNameUtf8) {
	FlutterBridge::HostPickSavePath(requestId, suggestedNameUtf8);
}

void CoreBridgeController::ReadTextFile(
		int64_t requestId,
		const std::string &pathUtf8) {
	const auto qPath = QString::fromStdString(pathUtf8);
	QJsonObject out;
	out[u"requestId"_q] = static_cast<qint64>(requestId);
	out[u"path"_q] = qPath;
	if (qPath.isEmpty()) {
		out[u"ok"_q] = false;
		out[u"content"_q] = QString();
		out[u"error"_q] = u"Empty path"_q;
		PostJsonEvent("text_file_loaded", ToUtf8Json(out));
		return;
	}
	QFile file(qPath);
	if (!file.open(QIODevice::ReadOnly)) {
		out[u"ok"_q] = false;
		out[u"content"_q] = QString();
		out[u"error"_q] = file.errorString();
		PostJsonEvent("text_file_loaded", ToUtf8Json(out));
		return;
	}
	constexpr qint64 kMaxReadBytes = 2 * 1024 * 1024;
	const auto bytes = file.read(kMaxReadBytes + 1);
	if (bytes.size() > kMaxReadBytes) {
		out[u"ok"_q] = false;
		out[u"content"_q] = QString();
		out[u"error"_q] = u"File exceeds 2 MB limit"_q;
		PostJsonEvent("text_file_loaded", ToUtf8Json(out));
		return;
	}
	out[u"ok"_q] = true;
	out[u"content"_q] = QString::fromUtf8(bytes);
	PostJsonEvent("text_file_loaded", ToUtf8Json(out));
}

void CoreBridgeController::WriteTextFile(
		int64_t requestId,
		const std::string &pathUtf8,
		const std::string &contentUtf8) {
	const auto qPath = QString::fromStdString(pathUtf8);
	QJsonObject out;
	out[u"requestId"_q] = static_cast<qint64>(requestId);
	out[u"path"_q] = qPath;
	if (qPath.isEmpty()) {
		out[u"ok"_q] = false;
		out[u"error"_q] = u"Empty path"_q;
		PostJsonEvent("text_file_saved", ToUtf8Json(out));
		return;
	}
	QFileInfo fi(qPath);
	if (!fi.dir().exists()) {
		fi.dir().mkpath(u"."_q);
	}
	QFile file(qPath);
	if (!file.open(QIODevice::WriteOnly | QIODevice::Truncate)) {
		out[u"ok"_q] = false;
		out[u"error"_q] = file.errorString();
		PostJsonEvent("text_file_saved", ToUtf8Json(out));
		return;
	}
	const auto data = QByteArray::fromStdString(contentUtf8);
	const auto written = file.write(data);
	const bool ok = (written == data.size()) && file.flush();
	out[u"ok"_q] = ok;
	if (!ok) {
		out[u"error"_q] = file.errorString();
	}
	PostJsonEvent("text_file_saved", ToUtf8Json(out));
}


} // namespace FlutterBridge::detail
