#pragma once

#include <string>

class QJsonObject;

namespace Main {
class Session;
} // namespace Main

namespace FlutterBridge::SecretChats {

void Init(const std::string &workDirUtf8);
void OnSessionChanged(Main::Session *session);
void Shutdown();

void HandleAction(Main::Session *session, const QJsonObject &obj);
void HandleUpdate(Main::Session *session, const MTPUpdate &update);
void HandleDifferenceEncryptedMessages(
	Main::Session *session,
	const MTPVector<MTPEncryptedMessage> &messages);

} // namespace FlutterBridge::SecretChats
