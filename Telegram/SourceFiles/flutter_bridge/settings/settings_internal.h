#pragma once

#include "flutter_bridge/bridge_common.h"

namespace FlutterBridge::detail {

void ResetProxyChecksState();
void ResetSensitiveContentState();
void ResetPasskeysState();
void ResetBusinessState();
void ResetSpellcheckState();
void ResetDictLoaderState();

} // namespace FlutterBridge::detail
