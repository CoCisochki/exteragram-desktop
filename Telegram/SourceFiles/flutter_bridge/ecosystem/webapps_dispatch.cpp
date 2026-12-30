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

void ExtractThemeHex(
		const std::string &themeJsonUtf8,
		std::string &outHeaderHex,
		std::string &outBgHex) {
	outHeaderHex = "#17212b";
	outBgHex = "#17212b";
	const auto doc = QJsonDocument::fromJson(
		QByteArray::fromStdString(themeJsonUtf8));
	if (!doc.isObject()) {
		return;
	}
	const auto o = doc.object();
	const auto header = o.value(u"header_bg_color"_q).toString().toStdString();
	const auto bg = o.value(u"bg_color"_q).toString().toStdString();
	if (header.size() == 7 && header[0] == '#') {
		outHeaderHex = header;
	}
	if (bg.size() == 7 && bg[0] == '#') {
		outBgHex = bg;
	}
}


} // namespace

void CoreBridgeController::OpenWebApp(
		int64_t botPeerIdRaw,
		int64_t chatPeerIdRaw,
		const std::string &urlUtf8,
		const std::string &startParamUtf8,
		const std::string &themeParamsJsonUtf8) {
	if (!_session || botPeerIdRaw == 0) {
		return;
	}
	auto *botPeer = _session->data().peerLoaded(
		PeerId(static_cast<uint64>(botPeerIdRaw)));
	auto *bot = botPeer ? botPeer->asUser() : nullptr;
	if (!bot || !bot->isBot() || !PeerInputValid(bot)) {
		QJsonObject res;
		res[u"ok"_q] = false;
		res[u"action"_q] = u"open_webapp"_q;
		res[u"error"_q] = u"INVALID_BOT_PEER"_q;
		PostJsonEvent("wave5_action_result", ToUtf8Json(res));
		return;
	}
	auto *chatPeer = chatPeerIdRaw != 0
		? _session->data().peerLoaded(PeerId(static_cast<uint64>(chatPeerIdRaw)))
		: botPeer;
	if (!chatPeer || !PeerInputValid(chatPeer)) {
		QJsonObject res;
		res[u"ok"_q] = false;
		res[u"action"_q] = u"open_webapp"_q;
		res[u"error"_q] = u"INVALID_CHAT_PEER"_q;
		PostJsonEvent("wave5_action_result", ToUtf8Json(res));
		return;
	}
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	const auto title = bot->name().toStdString();
	std::string headerHex, bgHex;
	ExtractThemeHex(themeParamsJsonUtf8, headerHex, bgHex);
	const auto themeBytes = QByteArray::fromStdString(
		themeParamsJsonUtf8.empty() ? "{}" : themeParamsJsonUtf8);
	const auto urlBytes = QByteArray::fromStdString(urlUtf8);
	const auto startParam = QString::fromStdString(startParamUtf8);

	if (chatPeer) {
		using Flag = MTPmessages_RequestWebView::Flag;
		MTPmessages_RequestWebView::Flags flags = Flag::f_theme_params;
		if (!urlBytes.isEmpty()) flags |= Flag::f_url;
		if (!startParam.isEmpty()) flags |= Flag::f_start_param;
		_session->api().request(MTPmessages_RequestWebView(
			MTP_flags(flags),
			chatPeer->input(),
			bot->inputUser(),
			MTP_bytes(urlBytes),
			MTP_string(startParam),
			MTP_dataJSON(MTP_bytes(themeBytes)),
			MTP_string("tdesktop"),
			MTPInputReplyTo(),
			MTP_inputPeerEmpty()
		)).done([this, alive, capturedSession, title, headerHex, bgHex](
				const MTPWebViewResult &result) {
			if (!*alive || _session != capturedSession || !_session) return;
			const auto webUrl = qs(result.data().vurl()).toStdString();
			HostOpenWebAppWindow(title, webUrl, headerHex, bgHex);
		}).fail([this, alive, capturedSession](const MTP::Error &error) {
			if (!*alive || _session != capturedSession || !_session) return;
			QJsonObject res;
			res[u"ok"_q] = false;
			res[u"action"_q] = u"open_webapp"_q;
			res[u"error"_q] = error.type();
			PostJsonEvent("wave5_action_result", ToUtf8Json(res));
		}).send();
	} else {
		using Flag = MTPmessages_RequestSimpleWebView::Flag;
		MTPmessages_RequestSimpleWebView::Flags flags = Flag::f_theme_params;
		if (!urlBytes.isEmpty()) flags |= Flag::f_url;
		if (!startParam.isEmpty()) flags |= Flag::f_start_param;
		_session->api().request(MTPmessages_RequestSimpleWebView(
			MTP_flags(flags),
			bot->inputUser(),
			MTP_bytes(urlBytes),
			MTP_string(startParam),
			MTP_dataJSON(MTP_bytes(themeBytes)),
			MTP_string("tdesktop")
		)).done([this, alive, capturedSession, title, headerHex, bgHex](
				const MTPWebViewResult &result) {
			if (!*alive || _session != capturedSession || !_session) return;
			const auto webUrl = qs(result.data().vurl()).toStdString();
			HostOpenWebAppWindow(title, webUrl, headerHex, bgHex);
		}).fail([this, alive, capturedSession](const MTP::Error &error) {
			if (!*alive || _session != capturedSession || !_session) return;
			QJsonObject res;
			res[u"ok"_q] = false;
			res[u"action"_q] = u"open_webapp"_q;
			res[u"error"_q] = error.type();
			PostJsonEvent("wave5_action_result", ToUtf8Json(res));
		}).send();
	}
}

void CoreBridgeController::OpenMainWebApp(
		int64_t botPeerIdRaw,
		int64_t chatPeerIdRaw,
		const std::string &startParamUtf8,
		const std::string &themeParamsJsonUtf8) {
	if (!_session) {
		return;
	}
	const auto emitError = [](const char *err) {
		QJsonObject res;
		res[u"ok"_q] = false;
		res[u"action"_q] = u"open_main_webapp"_q;
		res[u"error"_q] = QString::fromLatin1(err);
		PostJsonEvent("wave5_action_result", ToUtf8Json(res));
	};
	if (botPeerIdRaw == 0) {
		emitError("INVALID_BOT_PEER");
		return;
	}
	auto *botPeer = _session->data().peerLoaded(
		PeerId(static_cast<uint64>(botPeerIdRaw)));
	auto *bot = botPeer ? botPeer->asUser() : nullptr;
	if (!bot || !bot->isBot() || !PeerInputValid(bot)) {
		emitError("INVALID_BOT_PEER");
		return;
	}
	auto *chatPeer = chatPeerIdRaw != 0
		? _session->data().peerLoaded(PeerId(static_cast<uint64>(chatPeerIdRaw)))
		: botPeer;
	if (!chatPeer || !PeerInputValid(chatPeer)) {
		emitError("INVALID_CHAT_PEER");
		return;
	}
	const auto alive = _aliveToken;
	auto *capturedSession = _session;
	const auto title = bot->name().toStdString();
	std::string headerHex, bgHex;
	ExtractThemeHex(themeParamsJsonUtf8, headerHex, bgHex);
	const auto themeBytes = QByteArray::fromStdString(
		themeParamsJsonUtf8.empty() ? "{}" : themeParamsJsonUtf8);
	const auto startParam = QString::fromStdString(startParamUtf8);

	using Flag = MTPmessages_RequestMainWebView::Flag;
	MTPmessages_RequestMainWebView::Flags flags = Flag::f_theme_params;
	if (!startParam.isEmpty()) flags |= Flag::f_start_param;
	_session->api().request(MTPmessages_RequestMainWebView(
		MTP_flags(flags),
		chatPeer->input(),
		bot->inputUser(),
		MTP_string(startParam),
		MTP_dataJSON(MTP_bytes(themeBytes)),
		MTP_string("tdesktop")
	)).done([this, alive, capturedSession, title, headerHex, bgHex](
			const MTPWebViewResult &result) {
		if (!*alive || _session != capturedSession || !_session) return;
		const auto webUrl = qs(result.data().vurl()).toStdString();
		HostOpenWebAppWindow(title, webUrl, headerHex, bgHex);
	}).fail([this, alive, capturedSession](const MTP::Error &error) {
		if (!*alive || _session != capturedSession || !_session) return;
		QJsonObject res;
		res[u"ok"_q] = false;
		res[u"action"_q] = u"open_main_webapp"_q;
		res[u"error"_q] = error.type();
		PostJsonEvent("wave5_action_result", ToUtf8Json(res));
	}).send();
}


} // namespace FlutterBridge::detail

namespace FlutterBridge {

using detail::TryController;

void DispatchLoadPremiumStars() {
	DispatchOnQtMain([] {
		if (auto *c = TryController()) c->LoadPremiumStars();
	});
}

void DispatchLoadStarGifts(int64_t peerIdRaw) {
	DispatchOnQtMain([peerIdRaw] {
		if (auto *c = TryController()) c->LoadStarGifts(peerIdRaw);
	});
}

void DispatchLoadStarGiftsPaged(
		uint64_t peerIdRaw,
		std::string offsetUtf8,
		int32_t collectionId,
		int32_t sortFlags) {
	DispatchOnQtMain([
			peerIdRaw,
			offsetUtf8 = std::move(offsetUtf8),
			collectionId,
			sortFlags] {
		if (auto *c = TryController()) {
			c->LoadStarGiftsPaged(peerIdRaw, offsetUtf8, collectionId, sortFlags);
		}
	});
}

void DispatchLoadBoosts(int64_t peerIdRaw) {
	DispatchOnQtMain([peerIdRaw] {
		if (auto *c = TryController()) c->LoadBoosts(peerIdRaw);
	});
}

void DispatchApplyBoost(int64_t peerIdRaw, std::string slotsJsonUtf8) {
	DispatchOnQtMain([peerIdRaw, slotsJsonUtf8 = std::move(slotsJsonUtf8)] {
		if (auto *c = TryController()) c->ApplyBoost(peerIdRaw, slotsJsonUtf8);
	});
}

void DispatchGlobalSearchTabbed(
		std::string tabUtf8,
		std::string queryUtf8,
		int32_t offsetRate,
		int64_t offsetPeerIdRaw,
		int64_t offsetId) {
	DispatchOnQtMain([tabUtf8 = std::move(tabUtf8), queryUtf8 = std::move(queryUtf8),
			offsetRate, offsetPeerIdRaw, offsetId] {
		if (auto *c = TryController()) {
			c->GlobalSearchTabbed(tabUtf8, queryUtf8, offsetRate, offsetPeerIdRaw, offsetId);
		}
	});
}

void DispatchExportChat(
		int64_t peerIdRaw,
		std::string formatUtf8,
		int32_t limit) {
	DispatchOnQtMain([peerIdRaw, formatUtf8 = std::move(formatUtf8), limit] {
		if (auto *c = TryController()) c->ExportChat(peerIdRaw, formatUtf8, limit);
	});
}

void DispatchCancelExportChat() {
	DispatchOnQtMain([] {
		if (auto *c = TryController()) c->CancelExportChat();
	});
}

void DispatchOpenWebApp(
		int64_t botPeerIdRaw,
		int64_t chatPeerIdRaw,
		std::string urlUtf8,
		std::string startParamUtf8,
		std::string themeParamsJsonUtf8) {
	DispatchOnQtMain([botPeerIdRaw, chatPeerIdRaw, urlUtf8 = std::move(urlUtf8),
			startParamUtf8 = std::move(startParamUtf8),
			themeParamsJsonUtf8 = std::move(themeParamsJsonUtf8)] {
		if (auto *c = TryController()) {
			c->OpenWebApp(botPeerIdRaw, chatPeerIdRaw, urlUtf8, startParamUtf8, themeParamsJsonUtf8);
		}
	});
}

void DispatchOpenMainWebApp(
		int64_t botPeerIdRaw,
		int64_t chatPeerIdRaw,
		std::string startParamUtf8,
		std::string themeParamsJsonUtf8) {
	DispatchOnQtMain([botPeerIdRaw, chatPeerIdRaw, startParamUtf8 = std::move(startParamUtf8),
			themeParamsJsonUtf8 = std::move(themeParamsJsonUtf8)] {
		if (auto *c = TryController()) {
			c->OpenMainWebApp(botPeerIdRaw, chatPeerIdRaw, startParamUtf8, themeParamsJsonUtf8);
		}
	});
}

void DispatchWalletAction(std::string jsonUtf8) {
	DispatchOnQtMain([jsonUtf8 = std::move(jsonUtf8)] {
		if (auto *c = TryController()) c->WalletAction(jsonUtf8);
	});
}

void DispatchLoadResaleStarGifts(
		uint64_t giftId,
		std::string sortModeUtf8,
		bool starsOnly,
		bool tonOnly,
		std::string offsetUtf8) {
	DispatchOnQtMain([giftId, sortModeUtf8 = std::move(sortModeUtf8),
			starsOnly, tonOnly, offsetUtf8 = std::move(offsetUtf8)] {
		if (auto *c = TryController()) {
			c->LoadResaleStarGifts(giftId, sortModeUtf8, starsOnly, tonOnly, offsetUtf8);
		}
	});
}

void DispatchBuyResaleStarGift(
		std::string slugUtf8,
		int64_t toPeerIdRaw,
		bool payTon,
		std::string messageUtf8,
		bool showName) {
	DispatchOnQtMain([slugUtf8 = std::move(slugUtf8), toPeerIdRaw, payTon,
			messageUtf8 = std::move(messageUtf8), showName] {
		if (auto *c = TryController()) {
			c->BuyResaleStarGift(slugUtf8, toPeerIdRaw, payTon, messageUtf8, showName);
		}
	});
}

void DispatchUpdateStarGiftPrice(
		std::string savedIdUtf8,
		int64_t amount,
		bool isTon) {
	DispatchOnQtMain([savedIdUtf8 = std::move(savedIdUtf8), amount, isTon] {
		if (auto *c = TryController()) {
			c->UpdateStarGiftPrice(savedIdUtf8, amount, isTon);
		}
	});
}

void DispatchLoadStarGiftUpgradePreview(uint64_t giftId) {
	DispatchOnQtMain([giftId] {
		if (auto *c = TryController()) c->LoadStarGiftUpgradePreview(giftId);
	});
}

void DispatchUpgradeStarGift(
		std::string savedIdUtf8,
		bool keepOriginalDetails,
		bool payStars) {
	DispatchOnQtMain([savedIdUtf8 = std::move(savedIdUtf8), keepOriginalDetails, payStars] {
		if (auto *c = TryController()) {
			c->UpgradeStarGift(savedIdUtf8, keepOriginalDetails, payStars);
		}
	});
}

void DispatchTransferStarGift(
		std::string savedIdUtf8,
		int64_t toPeerIdRaw,
		bool payStars) {
	DispatchOnQtMain([savedIdUtf8 = std::move(savedIdUtf8), toPeerIdRaw, payStars] {
		if (auto *c = TryController()) {
			c->TransferStarGift(savedIdUtf8, toPeerIdRaw, payStars);
		}
	});
}

void DispatchStarGiftAuction(std::string jsonUtf8) {
	DispatchOnQtMain([jsonUtf8 = std::move(jsonUtf8)] {
		if (auto *c = TryController()) c->StarGiftAuction(jsonUtf8);
	});
}

void DispatchStarGiftOffer(std::string jsonUtf8) {
	DispatchOnQtMain([jsonUtf8 = std::move(jsonUtf8)] {
		if (auto *c = TryController()) c->StarGiftOffer(jsonUtf8);
	});
}

void DispatchStarGiftCraft(std::string jsonUtf8) {
	DispatchOnQtMain([jsonUtf8 = std::move(jsonUtf8)] {
		if (auto *c = TryController()) c->StarGiftCraft(jsonUtf8);
	});
}

void DispatchStarGiftCollections(std::string jsonUtf8) {
	DispatchOnQtMain([jsonUtf8 = std::move(jsonUtf8)] {
		if (auto *c = TryController()) c->StarGiftCollections(jsonUtf8);
	});
}

void DispatchWearStarGift(uint64_t collectibleId, std::string modeUtf8) {
	DispatchOnQtMain([collectibleId, modeUtf8 = std::move(modeUtf8)] {
		if (auto *c = TryController()) c->WearStarGift(collectibleId, modeUtf8);
	});
}

void DispatchLoadInstantView(std::string urlUtf8, int64_t hash) {
	DispatchOnQtMain([urlUtf8 = std::move(urlUtf8), hash] {
		if (auto *c = TryController()) c->LoadInstantView(urlUtf8, hash);
	});
}

void DispatchExportAction(std::string jsonUtf8) {
	DispatchOnQtMain([jsonUtf8 = std::move(jsonUtf8)] {
		if (auto *c = TryController()) c->ExportAction(jsonUtf8);
	});
}

void DispatchPasteClipboardRich() {
	DispatchOnQtMain([] {
		if (auto *c = TryController()) c->PasteClipboardRich();
	});
}

void DispatchPickSavePath(
		int64_t requestId,
		std::string suggestedNameUtf8) {
	DispatchOnQtMain([requestId, suggestedNameUtf8 = std::move(suggestedNameUtf8)] {
		if (auto *c = TryController()) {
			c->PickSavePath(requestId, suggestedNameUtf8);
		}
	});
}

void DispatchReadTextFile(int64_t requestId, std::string pathUtf8) {
	DispatchOnQtMain([requestId, pathUtf8 = std::move(pathUtf8)] {
		if (auto *c = TryController()) c->ReadTextFile(requestId, pathUtf8);
	});
}

void DispatchWriteTextFile(
		int64_t requestId,
		std::string pathUtf8,
		std::string contentUtf8) {
	DispatchOnQtMain([requestId, pathUtf8 = std::move(pathUtf8),
			contentUtf8 = std::move(contentUtf8)] {
		if (auto *c = TryController()) {
			c->WriteTextFile(requestId, pathUtf8, contentUtf8);
		}
	});
}

void DispatchLoadStarsTransactions(
		std::string filterUtf8,
		std::string offsetUtf8) {
	DispatchOnQtMain([filterUtf8 = std::move(filterUtf8),
			offsetUtf8 = std::move(offsetUtf8)] {
		if (auto *c = TryController()) {
			c->LoadStarsTransactions(filterUtf8, offsetUtf8);
		}
	});
}

void DispatchLoadAffiliatePrograms(
		std::string modeUtf8,
		std::string offsetUtf8) {
	DispatchOnQtMain([modeUtf8 = std::move(modeUtf8),
			offsetUtf8 = std::move(offsetUtf8)] {
		if (auto *c = TryController()) {
			c->LoadAffiliatePrograms(modeUtf8, offsetUtf8);
		}
	});
}

void ResetWalletBridgeState() {
	detail::ResetWalletBridgeStateImpl();
}

} // namespace FlutterBridge
