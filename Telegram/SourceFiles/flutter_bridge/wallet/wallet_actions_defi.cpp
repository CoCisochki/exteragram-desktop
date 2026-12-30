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
#include "flutter_bridge/wallet/wallet_internal.h"

namespace FlutterBridge::detail {

bool HandleWalletDefiAction(
		const WalletActionContext &ctx,
		Wallet::Session &w,
		const QJsonObject &o,
		const QString &action,
		const QString &passcode) {
	auto *capturedSession = ctx.session;
	const auto alive = ctx.alive;
	const auto isAlive = ctx.isAlive;
	const auto reloadState = ctx.reloadState;
	const auto emitResult = [emitRaw = ctx.emitRaw](
			bool ok,
			const QString &error = QString(),
			QJsonObject extra = QJsonObject()) {
		emitRaw(ok, error, std::move(extra));
	};

	if (action == u"send_nft"_q) {
		const auto nftAddr = o.contains(u"address"_q)
			? o.value(u"address"_q).toString()
			: o.value(u"collectible"_q).toString();
		const auto dest = o.value(u"destination"_q).toString().trimmed();
		const auto comment = o.value(u"comment"_q).toString();
		if (nftAddr.isEmpty() || dest.isEmpty()) {
			emitResult(false, u"INVALID_NFT_SEND_ARGS"_q);
			return true;
		}
		ResolveWalletDestination(
			w,
			dest,
			[isAlive, reloadState, alive, capturedSession, nftAddr, comment, passcode, emitResult](
					QString resolvedAddr,
					bool bounce) {
				if (!isAlive()) return;
				AcquireHeadlessKeyAuth(
					capturedSession,
					alive,
					passcode,
					false,
					[isAlive, reloadState, alive, capturedSession, nftAddr, resolvedAddr, bounce, comment, emitResult](
							Wallet::KeyAuthorization auth) {
						if (!isAlive()) return;
						auto &wallet = capturedSession->wallet();
						const auto owner = EnsureWalletPreviewOwner(capturedSession, wallet);
						Wallet::SendArgs args;
						args.destination = resolvedAddr;
						args.collectible = nftAddr;
						args.amountNano = Wallet::CollectibleTransferAttachedNanos();
						args.comment = Wallet::SendComment{ .text = comment, .isPublic = true };
						args.bounce = bounce;
						wallet.estimateFee(
							auth,
							owner,
							args,
							[isAlive, reloadState, alive, capturedSession, auth, emitResult](Wallet::FeeResult res) mutable {
								if (!isAlive()) return;
								if (res.error != Wallet::SendError::None || !res.prepared) {
									emitResult(false, WalletSendErrorString(res.error));
									return;
								}
								capturedSession->wallet().send(
									std::move(auth),
									std::move(res.prepared),
									[isAlive, reloadState, alive, capturedSession, emitResult](Wallet::SendError err) {
										if (!isAlive()) return;
										const bool pending = (err == Wallet::SendError::SubmissionUnknown);
										const bool ok = (err == Wallet::SendError::None) || pending;
										QJsonObject ex;
										ex[u"pending"_q] = pending;
										emitResult(ok, WalletSendErrorString(err), ex);
									});
							});
					},
					[emitResult](QString err) { emitResult(false, err); });
			},
			[emitResult](QString err) { emitResult(false, err); });
	} else if (action == u"move_gift_to_telegram"_q) {
		const auto nftAddr = o.contains(u"address"_q)
			? o.value(u"address"_q).toString()
			: o.value(u"collectible"_q).toString();
		auto slug = o.value(u"slug"_q).toString();
		if (slug.isEmpty() && !nftAddr.isEmpty()) {
			const auto canonNft = Wallet::CanonicalAddress(nftAddr);
			if (!canonNft.isEmpty()) {
				for (const auto &c : w.collectibles()) {
					if (!c.address.isEmpty()
							&& Wallet::CanonicalAddress(c.address) == canonNft
							&& c.gift && c.gift->unique) {
						slug = c.gift->unique->slug;
						break;
					}
				}
			}
		}
		if (nftAddr.isEmpty() || slug.isEmpty()) {
			emitResult(false, u"INVALID_GIFT_MOVE_ARGS"_q);
			return true;
		}
		Wallet::RequestGiftDeposit(
			capturedSession,
			nftAddr,
			slug,
			[isAlive, reloadState, alive, capturedSession, passcode, emitResult](Wallet::GiftDeposit deposit) {
				if (!isAlive()) return;
				if (deposit.error != Wallet::GiftDepositError::None) {
					emitResult(false, deposit.type.isEmpty() ? u"DEPOSIT_FAILED"_q : deposit.type);
					return;
				}
				AcquireHeadlessKeyAuth(
					capturedSession,
					alive,
					passcode,
					false,
					[isAlive, reloadState, alive, capturedSession, args = std::move(deposit.args), emitResult](
							Wallet::KeyAuthorization auth) {
						if (!isAlive()) return;
						auto &wallet = capturedSession->wallet();
						const auto owner = EnsureWalletPreviewOwner(capturedSession, wallet);
						wallet.estimateFee(
							auth,
							owner,
							args,
							[isAlive, reloadState, alive, capturedSession, auth, emitResult](Wallet::FeeResult res) mutable {
								if (!isAlive()) return;
								if (res.error != Wallet::SendError::None || !res.prepared) {
									emitResult(false, WalletSendErrorString(res.error));
									return;
								}
								capturedSession->wallet().send(
									std::move(auth),
									std::move(res.prepared),
									[isAlive, reloadState, alive, capturedSession, emitResult](Wallet::SendError err) {
										if (!isAlive()) return;
										const bool pending = (err == Wallet::SendError::SubmissionUnknown);
										const bool ok = (err == Wallet::SendError::None) || pending;
										QJsonObject ex;
										ex[u"pending"_q] = pending;
										emitResult(ok, WalletSendErrorString(err), ex);
									});
							});
					},
					[emitResult](QString err) { emitResult(false, err); });
			});
	} else if (action == u"load_staking"_q) {
		w.requestStakingInfo([isAlive, reloadState, alive, capturedSession, emitResult](std::optional<Wallet::StakingInfo> info) {
			if (!isAlive()) return;
			QJsonObject ex;
			ex[u"available"_q] = info.has_value();
			if (info) {
				ex[u"stakedNano"_q] = QString::number(static_cast<qint64>(info->stakedNano));
				ex[u"availableNano"_q] = QString::number(static_cast<qint64>(info->availableNano));
				ex[u"pendingNano"_q] = QString::number(static_cast<qint64>(info->pendingNano));
				ex[u"yearlyNano"_q] = QString::number(static_cast<qint64>(info->yearlyNano));
				ex[u"apr"_q] = info->apr;
				ex[u"roundClosesAt"_q] = static_cast<qint64>(info->roundClosesAt);
				ex[u"halted"_q] = info->halted;
				ex[u"depositsClosed"_q] = info->depositsClosed;
			}
			PostJsonEvent("wallet_staking", ToUtf8Json(ex));
			emitResult(info.has_value(), info ? QString() : u"STAKING_UNAVAILABLE"_q, ex);
		});
	} else if (action == u"stake"_q || action == u"unstake"_q) {
		const auto kind = (action == u"stake"_q)
			? Wallet::StakingKind::Stake
			: Wallet::StakingKind::Unstake;
		const bool all = o.value(u"all"_q).toBool(false);
		const auto parsedAmount = o.contains(u"amountNano"_q)
			? ParseExactInt64(o.value(u"amountNano"_q))
			: std::optional<int64_t>(0);
		if (!all && (!parsedAmount || *parsedAmount <= 0)) {
			emitResult(false, u"INVALID_AMOUNT"_q);
			return true;
		}
		const int64_t amountNano = all ? 0 : *parsedAmount;
		auto &ws = WalletState();
		if (ws.stakingLifetime) {
			emitResult(false, u"STAKING_REQUEST_IN_FLIGHT"_q);
			return true;
		}
		ws.stakingLifetime = w.requestStakingTransfer(
			kind,
			amountNano,
			all,
			[isAlive, reloadState, alive, capturedSession, passcode, emitResult](Wallet::ServedOperation op) {
				if (!isAlive()) return;
				WalletState().stakingLifetime.destroy();
				auto &wallet = capturedSession->wallet();
				const auto owner = EnsureWalletPreviewOwner(capturedSession, wallet);
				wallet.estimateServed(
					owner,
					op,
					[isAlive, reloadState, alive, capturedSession, passcode, emitResult](Wallet::FeeResult res) {
						if (!isAlive()) return;
						if (res.error != Wallet::SendError::None || !res.prepared) {
							emitResult(false, WalletSendErrorString(res.error));
							return;
						}
						AcquireHeadlessKeyAuth(
							capturedSession,
							alive,
							passcode,
							false,
							[isAlive, reloadState, alive, capturedSession, prepared = std::move(res.prepared), emitResult](
									Wallet::KeyAuthorization auth) mutable {
								if (!isAlive()) return;
								capturedSession->wallet().sendServed(
									std::move(auth),
									std::move(prepared),
									[isAlive, reloadState, alive, capturedSession, emitResult](Wallet::ServedResult sr) {
										if (!isAlive()) return;
										const bool ok = (sr.outcome == Wallet::ServedOutcome::Accepted
											|| sr.outcome == Wallet::ServedOutcome::Uncertain);
										QJsonObject ex;
										ex[u"gasless"_q] = sr.gasless;
										ex[u"messageHash"_q] = QString::fromLatin1(sr.messageHash.toHex());
										emitResult(ok, sr.errorType, ex);
									});
							},
							[emitResult](QString err) { emitResult(false, err); });
					});
			},
			[isAlive, emitResult](const MTP::Error &err) {
				if (!isAlive()) return;
				WalletState().stakingLifetime.destroy();
				emitResult(false, err.type());
			});
	} else if (action == u"request_onramp"_q) {
		auto addr = o.value(u"address"_q).toString();
		if (addr.isEmpty()
				&& w.presence() == Wallet::Presence::Ready
				&& w.address().has_value()
				&& !w.address()->isEmpty()) {
			addr = w.addressFriendly(false);
		}
		auto cur = o.contains(u"currency"_q)
			? o.value(u"currency"_q).toString()
			: o.value(u"baseCurrency"_q).toString();
		if (cur.isEmpty()) cur = w.rates().current().currency;
		w.onramp().requestSessionUrl(addr, cur, [isAlive, reloadState, alive, capturedSession, emitResult](QString url) {
			if (!isAlive()) return;
			QJsonObject ex;
			ex[u"url"_q] = url;
			PostJsonEvent("wallet_onramp_url", ToUtf8Json(ex));
			emitResult(!url.isEmpty(), url.isEmpty() ? u"ONRAMP_UNAVAILABLE"_q : QString(), ex);
		});
	} else if (action == u"save_card"_q) {
		Wallet::OwnCardState desired;
		desired.background = o.contains(u"background"_q)
			? o.value(u"background"_q).toString()
			: o.value(u"backgroundAddress"_q).toString();
		const auto &collectibles = w.collectibles();
		const auto &existingStickers = w.ownCard().shown().stickers;
		int stringIdx = 0;
		for (const auto &v : o.value(u"stickers"_q).toArray()) {
			const auto isMap = v.isObject();
			const auto so = isMap ? v.toObject() : QJsonObject();
			const auto addr = isMap ? so.value(u"address"_q).toString() : v.toString();
			if (addr.isEmpty()) continue;
			const auto canonAddr = Wallet::CanonicalAddress(addr);
			if (canonAddr.isEmpty()) continue;
			std::shared_ptr<const Data::StarGift> foundGift;
			for (const auto &c : collectibles) {
				if (!c.address.isEmpty()
						&& Wallet::CanonicalAddress(c.address) == canonAddr) {
					foundGift = c.gift;
					break;
				}
			}
			if (!foundGift) continue;
			Data::WalletCardSticker st;
			st.address = addr;
			st.gift = std::move(foundGift);
			if (isMap) {
				st.area.geometry = QRectF(
					so.value(u"x"_q).toDouble(),
					so.value(u"y"_q).toDouble(),
					so.value(u"width"_q).toDouble(0.2),
					so.value(u"height"_q).toDouble(0.2));
				st.area.rotation = so.value(u"rotation"_q).toDouble();
				st.area.radius = so.value(u"radius"_q).toDouble();
			} else {
				bool reused = false;
				for (const auto &ex : existingStickers) {
					if (!ex.address.isEmpty()
							&& Wallet::CanonicalAddress(ex.address) == canonAddr) {
						st.area = ex.area;
						reused = true;
						break;
					}
				}
				if (!reused) {
					st.area.geometry = QRectF(
						0.15 + (stringIdx % 3) * 0.25,
						0.20 + (stringIdx / 3) * 0.25,
						0.2,
						0.2);
				}
				++stringIdx;
			}
			desired.stickers.push_back(std::move(st));
		}
		const auto change = w.ownCard().save(std::move(desired));
		const bool ok = (change == Wallet::OwnCardChange::Applied
			|| change == Wallet::OwnCardChange::Unchanged);
		const auto err = (change == Wallet::OwnCardChange::NotReady)
			? u"CARD_NOT_READY"_q
			: (change == Wallet::OwnCardChange::Limit)
			? u"CARD_STICKER_LIMIT"_q
			: (change == Wallet::OwnCardChange::Invalid)
			? u"CARD_INVALID"_q
			: QString();
		emitResult(ok, err);
		if (ok) reloadState();
	} else if (action == u"tonconnect_connect"_q) {
		const auto url = o.contains(u"url"_q)
			? o.value(u"url"_q).toString()
			: o.value(u"link"_q).toString();
		const auto link = Wallet::ParseTonConnectLink(url);
		if (!link || link->kind != Wallet::TonConnectLinkKind::Connect) {
			emitResult(false, u"INVALID_TONCONNECT_LINK"_q);
			return true;
		}
		capturedSession->api().request(MTPwallet_TonConnectCreateSession(
			MTP_string(link->clientId),
			MTP_string(link->manifestUrl)
		)).done([isAlive, reloadState, alive, capturedSession, link = *link, passcode, emitResult](
				const MTPTonConnectSession &sessionRes) {
			if (!isAlive()) return;
			auto info = Wallet::TonConnect::Parse(sessionRes);
			const auto sessionId = info.id;
			capturedSession->wallet().tonConnect().applyCreated(sessionRes);
			AcquireHeadlessKeyAuth(
				capturedSession,
				alive,
				passcode,
				false,
				[isAlive, reloadState, alive, capturedSession, sessionId, link, emitResult](
						Wallet::KeyAuthorization auth) {
					if (!isAlive()) return;
					capturedSession->wallet().tonConnect().acquireKeyWith(
						sessionId,
						auth,
						[isAlive, reloadState, alive, capturedSession, sessionId, link, auth, emitResult](
								Wallet::TonConnectKeyResult kr) {
							if (!isAlive()) return;
							if (!kr.key || kr.error != Wallet::TonConnectKeyError::None) {
								emitResult(false, u"TONCONNECT_KEY_FAILED"_q);
								return;
							}
							const auto key = kr.key;
							capturedSession->api().request(MTPwallet_TonConnectRegisterKey(
								MTP_long(sessionId),
								MTP_string(key.clientId)
							)).done([isAlive, reloadState, alive, capturedSession, sessionId, link, key, auth, emitResult](
									const MTPwallet_TonConnectChallenge &ch) {
								if (!isAlive()) return;
								auto &wallet = capturedSession->wallet();
								const auto *sInfo = wallet.tonConnect().session(sessionId);
								const auto domain = (sInfo && sInfo->manifest)
									? Wallet::TonConnectHost(sInfo->manifest->url)
									: Wallet::TonConnectHost(link.manifestUrl);
								const auto addr = wallet.address().value_or(QString());
								wallet.prepareTonConnectEvent(
									auth,
									key,
									{
										.challenge = ch.data().vchallenge().v,
										.eventId = ch.data().vevent_id().v,
										.address = addr,
										.proofDomain = domain,
										.proofPayload = link.proofPayload,
									},
									[isAlive, reloadState, alive, capturedSession, sessionId, link, emitResult](
											Wallet::TonConnectReply reply) {
										if (!isAlive()) return;
										using Flag = MTPwallet_TonConnectSubmitConnectResult::Flag;
										capturedSession->api().request(MTPwallet_TonConnectSubmitConnectResult(
											MTP_flags(link.traceId.isEmpty() ? Flag(0) : Flag::f_trace_id),
											MTP_long(sessionId),
											MTP_bytes(reply.challengeAnswer),
											MTP_bytes(reply.body),
											MTP_string(link.traceId)
										)).done([isAlive, reloadState, alive, capturedSession, emitResult](const MTPBool &ok) {
											if (!isAlive()) return;
											capturedSession->wallet().tonConnect().refreshSessions();
											reloadState();
											emitResult(mtpIsTrue(ok), mtpIsTrue(ok) ? QString() : u"CONNECT_FAILED"_q);
										}).fail([emitResult](const MTP::Error &err) {
											emitResult(false, err.type());
										}).send();
									},
									[emitResult](Wallet::TonConnectKeyError) {
										emitResult(false, u"TONCONNECT_PREPARE_FAILED"_q);
									});
							}).fail([emitResult](const MTP::Error &err) {
								emitResult(false, err.type());
							}).send();
						});
				},
				[emitResult](QString err) { emitResult(false, err); });
		}).fail([emitResult](const MTP::Error &err) {
			emitResult(false, err.type());
		}).send();
	} else if (action == u"tonconnect_disconnect"_q) {
		const auto idVal = o.contains(u"sessionId"_q)
			? o.value(u"sessionId"_q)
			: o.value(u"id"_q);
		Wallet::TonConnectSessionId sid = 0;
		if (idVal.isString()) {
			bool ok = false;
			const auto parsed = idVal.toString().trimmed().toULongLong(&ok);
			if (ok) {
				sid = static_cast<Wallet::TonConnectSessionId>(parsed);
			}
		} else if (const auto parsed = ParseExactInt64(idVal); parsed && *parsed > 0) {
			sid = static_cast<Wallet::TonConnectSessionId>(*parsed);
		}
		if (!sid) {
			emitResult(false, u"INVALID_SESSION_ID"_q);
			return true;
		}
		w.tonConnect().closeAnswered(sid);
		reloadState();
		emitResult(true);
	} else if (action == u"tonconnect_approve"_q || action == u"tonconnect_reject"_q) {
		const auto reqIdStr = o.contains(u"id"_q)
			? o.value(u"id"_q).toString()
			: o.value(u"requestId"_q).toString();
		auto &ws = WalletState();
		auto &pending = ws.pendingTonConnect;
		auto it = ranges::find_if(pending, [&](const PendingTonConnectEntry &e) {
			return e.idString == reqIdStr;
		});
		if (it == pending.end()) {
			emitResult(false, u"PENDING_REQUEST_NOT_FOUND"_q);
			return true;
		}
		const auto entry = *it;
		if (entry.expires <= base::unixtime::now()) {
			pending.erase(it);
			reloadState();
			emitResult(false, u"REQUEST_EXPIRED"_q);
			return true;
		}
		if (ws.tonConnectInFlight.contains(entry.idString)) {
			emitResult(false, u"REQUEST_IN_FLIGHT"_q);
			return true;
		}
		ws.tonConnectInFlight.insert(entry.idString);
		const auto finishResult = [isAlive, reloadState, alive, capturedSession, idStr = entry.idString, emitResult](
				bool ok,
				const QString &error = QString(),
				QJsonObject extra = QJsonObject()) {
			if (!isAlive()) return;
			WalletState().tonConnectInFlight.remove(idStr);
			emitResult(ok, error, std::move(extra));
		};
		const bool approve = (action == u"tonconnect_approve"_q);
		AcquireHeadlessKeyAuth(
			capturedSession,
			alive,
			passcode,
			false,
			[isAlive, reloadState, alive, capturedSession, entry, approve, finishResult](
					Wallet::KeyAuthorization auth) {
				if (!isAlive()) return;
				capturedSession->wallet().tonConnect().acquireKeyWith(
					entry.sessionId,
					auth,
					[isAlive, reloadState, alive, capturedSession, entry, approve, auth, finishResult](
							Wallet::TonConnectKeyResult kr) {
						if (!isAlive()) return;
						if (!kr.key || kr.error != Wallet::TonConnectKeyError::None) {
							finishResult(false, u"TONCONNECT_KEY_FAILED"_q);
							return;
						}
						const auto key = kr.key;
						auto &wallet = capturedSession->wallet();

						const auto claimAndSubmit = [isAlive, reloadState, alive, capturedSession, entry, key, finishResult](
								bool declined,
								QByteArray finalBody,
								Fn<void(Fn<void(const QByteArray &, bool, const QString &)>)> asyncProduceBody = nullptr) {
							if (!isAlive()) return;
							capturedSession->api().request(MTPwallet_TonConnectRegisterKey(
								MTP_long(entry.sessionId),
								MTP_string(key.clientId)
							)).done([isAlive, reloadState, alive, capturedSession, entry, key, declined, finalBody, asyncProduceBody, finishResult](
									const MTPwallet_TonConnectChallenge &ch) {
								if (!isAlive()) return;
								capturedSession->wallet().answerTonConnectChallenge(
									key,
									ch.data().vchallenge().v,
									[isAlive, reloadState, alive, capturedSession, entry, declined, finalBody, asyncProduceBody, finishResult](
											QByteArray answer) {
										if (!isAlive()) return;
										using CFlag = MTPwallet_TonConnectClaimRequest::Flag;
										capturedSession->api().request(MTPwallet_TonConnectClaimRequest(
											MTP_flags(CFlag::f_challenge_answer
												| (declined ? CFlag::f_declined : CFlag(0))),
											MTP_long(entry.sessionId),
											MTP_int(entry.msgId.bare),
											MTP_string(entry.request.id),
											MTP_bytes(answer)
										)).done([isAlive, reloadState, alive, capturedSession, entry, finalBody, asyncProduceBody, finishResult](
												const MTPBool &claimed) {
											if (!isAlive()) return;
											if (!mtpIsTrue(claimed)) {
												finishResult(false, u"TONCONNECT_CLAIM_REFUSED"_q);
												return;
											}
											const auto submitBody = [isAlive, reloadState, alive, capturedSession, entry, finishResult](
													const QByteArray &bodyToSend,
													bool txOk,
													const QString &txError) {
												if (!isAlive()) return;
												using SFlag = MTPwallet_TonConnectSubmitResponse::Flag;
												capturedSession->api().request(MTPwallet_TonConnectSubmitResponse(
													MTP_flags(entry.traceId.isEmpty() ? SFlag(0) : SFlag::f_trace_id),
													MTP_long(entry.sessionId),
													MTP_int(entry.msgId.bare),
													MTP_bytes(bodyToSend),
													MTP_string(entry.traceId)
												)).done([isAlive, reloadState, alive, capturedSession, entry, txOk, txError, finishResult](const MTPBool &ok) {
													if (!isAlive()) return;
													const bool sent = mtpIsTrue(ok);
													if (sent) {
														auto &pending = WalletState().pendingTonConnect;
														pending.erase(
															std::remove_if(
																pending.begin(),
																pending.end(),
																[&](const PendingTonConnectEntry &e) {
																	return e.idString == entry.idString;
																}),
															pending.end());
													}
													reloadState();
													if (!txOk) {
														finishResult(false, txError.isEmpty() ? u"SEND_FAILED"_q : txError);
													} else if (!txError.isEmpty()) {
														QJsonObject ex;
														ex[u"pending"_q] = true;
														finishResult(sent, txError, ex);
													} else {
														finishResult(sent, sent ? QString() : u"SUBMIT_FAILED"_q);
													}
												}).fail([finishResult](const MTP::Error &err) {
													finishResult(false, err.type());
												}).send();
											};
											if (asyncProduceBody) {
												asyncProduceBody(submitBody);
											} else {
												submitBody(finalBody, true, QString());
											}
										}).fail([finishResult](const MTP::Error &err) {
											finishResult(false, err.type());
										}).send();
									},
									[finishResult]() { finishResult(false, u"CHALLENGE_FAILED"_q); });
							}).fail([finishResult](const MTP::Error &err) {
								finishResult(false, err.type());
							}).send();
						};

						if (!approve) {
							wallet.encryptTonConnectResponse(
								key,
								entry.request.id,
								{ .error = Wallet::TonConnectError::UserDeclined },
								[claimAndSubmit](QByteArray body) {
									claimAndSubmit(true, std::move(body));
								},
								[finishResult]() { finishResult(false, u"ENCRYPT_FAILED"_q); });
						} else if (entry.request.kind == Wallet::TonConnectRequestKind::SignData
								&& entry.request.signData) {
							wallet.signTonConnectData(
								auth,
								key,
								entry.request.id,
								entry.request.signData,
								entry.domain,
								[claimAndSubmit](Wallet::TonConnectSignature sig) {
									claimAndSubmit(false, std::move(sig.body));
								},
								[finishResult](Wallet::TonConnectKeyError) {
									finishResult(false, u"SIGN_DATA_FAILED"_q);
								});
						} else if (entry.request.kind == Wallet::TonConnectRequestKind::SendTransaction
								&& entry.prepared) {
							const auto preRefusal = wallet.sendRefusal(entry.prepared, auth);
							if (preRefusal != Wallet::SendError::None) {
								finishResult(false, WalletSendErrorString(preRefusal));
								return;
							}
							wallet.encryptTonConnectResponse(
								key,
								entry.request.id,
								{ .error = Wallet::TonConnectError::Unknown },
								[isAlive, reloadState, alive, capturedSession, entry, key, auth, claimAndSubmit, finishResult](
										QByteArray notSentBody) {
									if (!isAlive()) return;
									claimAndSubmit(false, QByteArray(), [isAlive, reloadState, alive, capturedSession, entry, key, auth, notSentBody, finishResult](
											Fn<void(const QByteArray &, bool, const QString &)> submitBody) {
										if (!isAlive()) return;
										const auto refusal = capturedSession->wallet().sendRefusal(entry.prepared, auth);
										if (refusal != Wallet::SendError::None) {
											submitBody(notSentBody, false, WalletSendErrorString(refusal));
											return;
										}
										Wallet::TonConnectSendLink link{
											.operationId = QStringLiteral("tc_%1_%2")
												.arg(entry.sessionId)
												.arg(entry.msgId.bare)
												.toStdString(),
											.handoff = [](const QString &) { return true; },
										};
										capturedSession->wallet().sendTonConnect(
											auth,
											entry.prepared,
											std::move(link),
											[isAlive, reloadState, alive, capturedSession, entry, key, notSentBody, submitBody, finishResult](
													Wallet::TonConnectSendResult res) {
												if (!isAlive()) return;
												const bool submissionUnknownWithBoc =
													(res.error == Wallet::SendError::SubmissionUnknown)
													&& !res.signedBoc.isEmpty();
												if (res.signedBoc.isEmpty()
														|| (res.error != Wallet::SendError::None
															&& !submissionUnknownWithBoc)) {
													submitBody(
														notSentBody,
														false,
														res.error != Wallet::SendError::None
															? WalletSendErrorString(res.error)
															: u"EMPTY_SIGNED_BOC"_q);
													return;
												}
												capturedSession->wallet().encryptTonConnectResponse(
													key,
													entry.request.id,
													{ .signedBoc = res.signedBoc },
													[submitBody, submissionUnknownWithBoc](QByteArray body) {
														submitBody(
															body,
															true,
															submissionUnknownWithBoc
																? WalletSendErrorString(Wallet::SendError::SubmissionUnknown)
																: QString());
													},
													[reloadState, submitBody, notSentBody, submissionUnknownWithBoc, finishResult]() {
														if (submissionUnknownWithBoc) {
															reloadState();
															QJsonObject ex;
															ex[u"pending"_q] = true;
															ex[u"encryptFailed"_q] = true;
															finishResult(
																false,
																WalletSendErrorString(Wallet::SendError::SubmissionUnknown),
																ex);
															return;
														}
														submitBody(notSentBody, false, u"ENCRYPT_FAILED"_q);
													});
											});
									});
								},
								[finishResult]() { finishResult(false, u"ENCRYPT_FAILED"_q); });
						} else {
							finishResult(false, u"UNSUPPORTED_OR_UNPREPARED_REQUEST"_q);
						}
					});
			},
			[finishResult](QString err) { finishResult(false, err); });
	} else {
		return false;
	}
	return true;
}

} // namespace FlutterBridge::detail
