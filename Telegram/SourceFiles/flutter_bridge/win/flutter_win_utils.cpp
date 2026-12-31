#include "flutter_bridge/win/flutter_win_internal.h"

#include <algorithm>
#include <array>
#include <atomic>
#include <cctype>
#include <cerrno>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <cwchar>
#include <limits>
#include <vector>

namespace FlutterBridge {
namespace {

constexpr uint32_t kMaxPngDimension = 16384;
constexpr size_t kMaxDeflateBlock = 65535;
constexpr uint32_t kAdlerMod = 65521;

std::atomic<uint64_t> gTempSeq{1};

const std::array<uint32_t, 256> &Crc32Table() {
	static const auto kTable = [] {
		std::array<uint32_t, 256> t{};
		for (uint32_t i = 0; i < 256; ++i) {
			uint32_t c = i;
			for (int k = 0; k < 8; ++k) {
				c = (c & 1U) ? (0xEDB88320U ^ (c >> 1)) : (c >> 1);
			}
			t[i] = c;
		}
		return t;
	}();
	return kTable;
}

uint32_t UpdateCrc32(uint32_t crc, const uint8_t *data, size_t len) {
	const auto &table = Crc32Table();
	for (size_t i = 0; i < len; ++i) {
		crc = table[(crc ^ data[i]) & 0xFFU] ^ (crc >> 8);
	}
	return crc;
}

void UpdateAdler32(uint32_t &a, uint32_t &b, const uint8_t *data, size_t len) {
	for (size_t i = 0; i < len; ++i) {
		a = (a + data[i]) % kAdlerMod;
		b = (b + a) % kAdlerMod;
	}
}

void WriteBe32(uint8_t dst[4], uint32_t v) {
	dst[0] = static_cast<uint8_t>((v >> 24) & 0xFFU);
	dst[1] = static_cast<uint8_t>((v >> 16) & 0xFFU);
	dst[2] = static_cast<uint8_t>((v >> 8) & 0xFFU);
	dst[3] = static_cast<uint8_t>(v & 0xFFU);
}

bool WriteAll(HANDLE file, const void *data, size_t len) {
	const auto *ptr = static_cast<const uint8_t*>(data);
	while (len > 0) {
		const DWORD chunk = static_cast<DWORD>(std::min<size_t>(len, 1U << 20));
		DWORD written = 0;
		if (!WriteFile(file, ptr, chunk, &written, nullptr) || written == 0) {
			return false;
		}
		ptr += written;
		len -= written;
	}
	return true;
}

bool WriteChunk(HANDLE file, const uint8_t type[4], const uint8_t *data, uint32_t len) {
	uint8_t lenBytes[4];
	WriteBe32(lenBytes, len);
	if (!WriteAll(file, lenBytes, 4) || !WriteAll(file, type, 4)) return false;
	uint32_t crc = UpdateCrc32(0xFFFFFFFFU, type, 4);
	if (len > 0) {
		if (!WriteAll(file, data, len)) return false;
		crc = UpdateCrc32(crc, data, len);
	}
	uint8_t crcBytes[4];
	WriteBe32(crcBytes, crc ^ 0xFFFFFFFFU);
	return WriteAll(file, crcBytes, 4);
}

void AppendUtf8(std::string &out, uint32_t cp) {
	if (cp <= 0x7FU) {
		out.push_back(static_cast<char>(cp));
	} else if (cp <= 0x7FFU) {
		out.push_back(static_cast<char>(0xC0U | (cp >> 6)));
		out.push_back(static_cast<char>(0x80U | (cp & 0x3FU)));
	} else if (cp <= 0xFFFFU) {
		out.push_back(static_cast<char>(0xE0U | (cp >> 12)));
		out.push_back(static_cast<char>(0x80U | ((cp >> 6) & 0x3FU)));
		out.push_back(static_cast<char>(0x80U | (cp & 0x3FU)));
	} else if (cp <= 0x10FFFFU) {
		out.push_back(static_cast<char>(0xF0U | (cp >> 18)));
		out.push_back(static_cast<char>(0x80U | ((cp >> 12) & 0x3FU)));
		out.push_back(static_cast<char>(0x80U | ((cp >> 6) & 0x3FU)));
		out.push_back(static_cast<char>(0x80U | (cp & 0x3FU)));
	}
}

size_t SkipWs(const std::string &s, size_t i) {
	while (i < s.size() && std::isspace(static_cast<unsigned char>(s[i]))) ++i;
	return i;
}

size_t SkipJsonString(const std::string &s, size_t i) {
	if (i >= s.size() || s[i] != '"') return i;
	for (++i; i < s.size(); ++i) {
		if (s[i] == '\\') {
			if (++i >= s.size()) return s.size();
		} else if (s[i] == '"') {
			return i + 1;
		}
	}
	return s.size();
}

size_t SkipJsonValue(const std::string &s, size_t i) {
	i = SkipWs(s, i);
	if (i >= s.size()) return i;
	if (s[i] == '"') return SkipJsonString(s, i);
	if (s[i] == '{' || s[i] == '[') {
		int depth = 0;
		while (i < s.size()) {
			if (s[i] == '"') { i = SkipJsonString(s, i); continue; }
			if (s[i] == '{' || s[i] == '[') ++depth;
			else if ((s[i] == '}' || s[i] == ']') && --depth <= 0) return i + 1;
			++i;
		}
		return s.size();
	}
	while (i < s.size() && s[i] != ',' && s[i] != '}' && s[i] != ']'
			&& !std::isspace(static_cast<unsigned char>(s[i]))) {
		++i;
	}
	return i;
}

bool ParseHex4(const std::string &s, size_t pos, uint32_t &out) {
	if (pos + 4 > s.size()) return false;
	uint32_t v = 0;
	for (size_t k = 0; k < 4; ++k) {
		const char c = s[pos + k];
		v <<= 4;
		if (c >= '0' && c <= '9') v |= static_cast<uint32_t>(c - '0');
		else if (c >= 'a' && c <= 'f') v |= static_cast<uint32_t>(10 + c - 'a');
		else if (c >= 'A' && c <= 'F') v |= static_cast<uint32_t>(10 + c - 'A');
		else return false;
	}
	out = v;
	return true;
}

std::string ParseJsonStringAt(const std::string &s, size_t pos) {
	if (pos >= s.size() || s[pos] != '"') return {};
	std::string out;
	for (size_t i = pos + 1; i < s.size(); ++i) {
		const char c = s[i];
		if (c == '\\' && i + 1 < s.size()) {
			const char n = s[++i];
			if (n == '"' || n == '\\' || n == '/') out.push_back(n);
			else if (n == 'b') out.push_back('\b');
			else if (n == 'f') out.push_back('\f');
			else if (n == 'n') out.push_back('\n');
			else if (n == 'r') out.push_back('\r');
			else if (n == 't') out.push_back('\t');
			else if (n == 'u') {
				uint32_t cp = 0;
				if (ParseHex4(s, i + 1, cp)) {
					i += 4;
					if (cp >= 0xD800U && cp <= 0xDBFFU) {
						if (i + 6 < s.size() && s[i + 1] == '\\' && s[i + 2] == 'u') {
							uint32_t lo = 0;
							if (ParseHex4(s, i + 3, lo) && lo >= 0xDC00U && lo <= 0xDFFFU) {
								cp = 0x10000U + ((cp - 0xD800U) << 10) + (lo - 0xDC00U);
								i += 6;
							} else {
								cp = 0xFFFDU;
							}
						} else {
							cp = 0xFFFDU;
						}
					} else if (cp >= 0xDC00U && cp <= 0xDFFFU) {
						cp = 0xFFFDU;
					}
					AppendUtf8(out, cp);
				} else {
					AppendUtf8(out, 0xFFFDU);
					size_t skip = 0;
					while (skip < 4 && i + 1 + skip < s.size()
							&& s[i + 1 + skip] != '"' && s[i + 1 + skip] != '\\') {
						++skip;
					}
					i += skip;
				}
			} else out.push_back(n);
		} else if (c == '"') {
			return out;
		} else {
			out.push_back(c);
		}
	}
	return {};
}

// Top-level lookup so nested objects cannot shadow sibling keys.
size_t FindJsonValuePos(const std::string &json, const char *key) {
	if (!key) return std::string::npos;
	const std::string target(key);
	size_t i = SkipWs(json, 0);
	if (i >= json.size() || json[i] != '{') return std::string::npos;
	for (++i; i < json.size();) {
		i = SkipWs(json, i);
		if (i >= json.size() || json[i] == '}') return std::string::npos;
		if (json[i] == ',') { ++i; continue; }
		if (json[i] != '"') return std::string::npos;
		const std::string k = ParseJsonStringAt(json, i);
		i = SkipWs(json, SkipJsonString(json, i));
		if (i >= json.size() || json[i] != ':') return std::string::npos;
		i = SkipWs(json, i + 1);
		if (k == target) return i;
		i = SkipJsonValue(json, i);
	}
	return std::string::npos;
}

bool ComputeMaskParams(uint32_t mask, uint32_t &shift, uint32_t &maxVal) {
	if (mask == 0) { shift = 0; maxVal = 0; return false; }
	uint32_t s = 0, m = mask;
	while ((m & 1U) == 0U) { m >>= 1; ++s; }
	shift = s;
	maxVal = m;
	return true;
}

uint8_t ExtractMaskedChannel(uint32_t pixel, uint32_t shift, uint32_t maxVal) {
	if (maxVal == 0) return 255;
	const uint64_t val = (pixel >> shift) & maxVal;
	return static_cast<uint8_t>(
		std::min<uint64_t>(255, (val * 255ULL + (maxVal / 2U)) / maxVal));
}

bool IsJsonDelimiter(char c) {
	return c == '\0' || c == ',' || c == '}' || c == ']'
		|| std::isspace(static_cast<unsigned char>(c)) != 0;
}

bool StartsWithAsciiCaseInsensitive(const std::string &s, const char *prefix) {
	const size_t n = std::strlen(prefix);
	if (s.size() < n) return false;
	for (size_t i = 0; i < n; ++i) {
		if (std::tolower(static_cast<unsigned char>(s[i]))
				!= std::tolower(static_cast<unsigned char>(prefix[i]))) {
			return false;
		}
	}
	return true;
}

} // namespace

std::wstring Utf8ToWide(const std::string &utf8) {
	if (utf8.empty()
			|| utf8.size() > static_cast<size_t>(std::numeric_limits<int>::max())) {
		return {};
	}
	const int srcLen = static_cast<int>(utf8.size());
	const int needed = MultiByteToWideChar(CP_UTF8, 0, utf8.data(), srcLen, nullptr, 0);
	if (needed <= 0) return {};
	std::wstring out(static_cast<size_t>(needed), L'\0');
	return MultiByteToWideChar(CP_UTF8, 0, utf8.data(), srcLen, out.data(), needed) > 0
		? out
		: std::wstring();
}

std::string WideToUtf8(const std::wstring &wide) {
	if (wide.empty()
			|| wide.size() > static_cast<size_t>(std::numeric_limits<int>::max())) {
		return {};
	}
	const int srcLen = static_cast<int>(wide.size());
	const int needed = WideCharToMultiByte(
		CP_UTF8, 0, wide.data(), srcLen, nullptr, 0, nullptr, nullptr);
	if (needed <= 0) return {};
	std::string out(static_cast<size_t>(needed), '\0');
	return WideCharToMultiByte(
		CP_UTF8, 0, wide.data(), srcLen, out.data(), needed, nullptr, nullptr) > 0
		? out
		: std::string();
}

std::string EscapeJsonString(const std::string &s) {
	std::string out;
	out.reserve(s.size() + 8);
	for (size_t i = 0; i < s.size(); ++i) {
		const unsigned char c = static_cast<unsigned char>(s[i]);
		if (c == '"') out += "\\\"";
		else if (c == '\\') out += "\\\\";
		else if (c == '\b') out += "\\b";
		else if (c == '\f') out += "\\f";
		else if (c == '\n') out += "\\n";
		else if (c == '\r') out += "\\r";
		else if (c == '\t') out += "\\t";
		else if (c == 0xE2 && i + 2 < s.size()
				&& static_cast<unsigned char>(s[i + 1]) == 0x80
				&& (static_cast<unsigned char>(s[i + 2]) == 0xA8
					|| static_cast<unsigned char>(s[i + 2]) == 0xA9)) {
			// Escape U+2028/U+2029 so embedded JS string literals stay valid.
			out += (static_cast<unsigned char>(s[i + 2]) == 0xA8) ? "\\u2028" : "\\u2029";
			i += 2;
		} else if (c < 0x20) {
			char buf[8];
			std::snprintf(buf, sizeof(buf), "\\u%04x", static_cast<unsigned int>(c));
			out += buf;
		} else {
			out.push_back(static_cast<char>(c));
		}
	}
	return out;
}

bool HasJsonField(const std::string &json, const char *key) {
	return FindJsonValuePos(json, key) != std::string::npos;
}

std::string ExtractJsonStringField(const std::string &json, const char *key) {
	const size_t pos = FindJsonValuePos(json, key);
	return (pos != std::string::npos && pos < json.size() && json[pos] == '"')
		? ParseJsonStringAt(json, pos)
		: std::string();
}

std::string ExtractJsonRawField(const std::string &json, const char *key) {
	const size_t pos = FindJsonValuePos(json, key);
	if (pos == std::string::npos) return {};
	const size_t end = SkipJsonValue(json, pos);
	return (end > pos) ? json.substr(pos, end - pos) : std::string();
}

bool ExtractJsonBoolField(const std::string &json, const char *key, bool fallback) {
	const size_t pos = FindJsonValuePos(json, key);
	if (pos == std::string::npos) return fallback;
	if (json.compare(pos, 4, "true") == 0
			&& (pos + 4 == json.size() || IsJsonDelimiter(json[pos + 4]))) {
		return true;
	}
	if (json.compare(pos, 5, "false") == 0
			&& (pos + 5 == json.size() || IsJsonDelimiter(json[pos + 5]))) {
		return false;
	}
	if (json[pos] == '"') {
		const std::string v = ParseJsonStringAt(json, pos);
		if (v == "true" || v == "1") return true;
		if (v == "false" || v == "0") return false;
	}
	return fallback;
}

int64_t ExtractJsonInt64Field(const std::string &json, const char *key, int64_t fallback) {
	const size_t pos = FindJsonValuePos(json, key);
	if (pos == std::string::npos || pos >= json.size()) return fallback;
	std::string str;
	const bool fromString = (json[pos] == '"');
	const char *p = nullptr;
	if (fromString) {
		str = ParseJsonStringAt(json, pos);
		p = str.c_str();
	} else {
		p = json.c_str() + pos;
	}
	if (*p == '+' || (*p != '-' && !std::isdigit(static_cast<unsigned char>(*p)))) {
		return fallback;
	}
	errno = 0;
	char *end = nullptr;
	const long long v = std::strtoll(p, &end, 10);
	if (errno == ERANGE || !end || end == p) return fallback;
	if (fromString) {
		if (static_cast<size_t>(end - p) != str.size() || *end != '\0') return fallback;
	} else if (!IsJsonDelimiter(*end)) {
		return fallback;
	}
	return static_cast<int64_t>(v);
}

bool IsValidHexColor(const std::string &s) {
	if (s.size() != 7 || s[0] != '#') return false;
	return std::all_of(s.begin() + 1, s.end(), [](unsigned char c) {
		return std::isxdigit(c) != 0;
	});
}

bool IsAllowedWebAppUrl(const std::string &url) {
	const size_t schemeLen = StartsWithAsciiCaseInsensitive(url, "https://") ? 8
		: (StartsWithAsciiCaseInsensitive(url, "http://") ? 7 : 0);
	if (schemeLen == 0 || url.size() <= schemeLen) return false;
	for (unsigned char c : url) {
		if (c <= 0x20 || c == 0x7F
				|| c == '"' || c == '<' || c == '>' || c == '`'
				|| c == '{' || c == '}' || c == '|' || c == '^') {
			return false;
		}
	}
	size_t authEnd = url.size();
	for (size_t i = schemeLen; i < url.size(); ++i) {
		const char c = url[i];
		if (c == '/' || c == '?' || c == '#') {
			authEnd = i;
			break;
		}
		if (c == '@' || c == '\\') return false;
	}
	if (authEnd <= schemeLen) return false;
	if (url[schemeLen] == '[') {
		const size_t close = url.find(']', schemeLen + 1);
		if (close == std::string::npos || close >= authEnd || close == schemeLen + 1) {
			return false;
		}
		if (close + 1 < authEnd && url[close + 1] != ':') return false;
	} else {
		const size_t colon = url.find(':', schemeLen);
		const size_t hostEnd = (colon != std::string::npos && colon < authEnd) ? colon : authEnd;
		if (hostEnd == schemeLen) return false;
	}
	return true;
}

uint64_t GetWinTotalRamMb() {
	MEMORYSTATUSEX ms{};
	ms.dwLength = sizeof(ms);
	if (!GlobalMemoryStatusEx(&ms)) return 0;
	return static_cast<uint64_t>(ms.ullTotalPhys / (1024ULL * 1024ULL));
}

std::wstring GetWinExeDir() {
	std::wstring buf(MAX_PATH, L'\0');
	for (;;) {
		const DWORD len = GetModuleFileNameW(nullptr, buf.data(), static_cast<DWORD>(buf.size()));
		if (len == 0) return {};
		if (len < buf.size()) { buf.resize(len); break; }
		if (buf.size() >= 32768) return {};
		buf.resize(buf.size() * 2, L'\0');
	}
	const size_t slash = buf.find_last_of(L"\\/");
	return (slash == std::wstring::npos) ? std::wstring() : buf.substr(0, slash);
}

std::wstring GetWinTempFilePath(const std::wstring &prefix, const std::wstring &ext) {
	std::wstring dir(MAX_PATH + 1, L'\0');
	const DWORD len = GetTempPathW(static_cast<DWORD>(dir.size()), dir.data());
	if (len == 0 || len >= dir.size()) {
		dir = L".\\";
	} else {
		dir.resize(len);
		if (!dir.empty() && dir.back() != L'\\' && dir.back() != L'/') dir.push_back(L'\\');
	}
	const uint64_t seq = gTempSeq.fetch_add(1, std::memory_order_relaxed);
	wchar_t suffix[96];
	std::swprintf(
		suffix, sizeof(suffix) / sizeof(suffix[0]), L"_%lu_%llu_%llu",
		static_cast<unsigned long>(GetCurrentProcessId()),
		static_cast<unsigned long long>(GetTickCount64()),
		static_cast<unsigned long long>(seq));
	return dir + prefix + suffix + ext;
}

bool WriteRgbaToPngFile(
		const std::wstring &path,
		const uint8_t *rgba,
		uint32_t width,
		uint32_t height,
		uint32_t strideBytes) {
	if (path.empty() || !rgba || width == 0 || height == 0
			|| width > kMaxPngDimension || height > kMaxPngDimension) {
		return false;
	}
	const uint64_t rowBytes64 = static_cast<uint64_t>(width) * 4ULL;
	if (static_cast<uint64_t>(strideBytes) < rowBytes64) return false;
	const uint64_t rawTotal64 = (1ULL + rowBytes64) * static_cast<uint64_t>(height);
	const uint64_t numBlocks64 = (rawTotal64 + kMaxDeflateBlock - 1) / kMaxDeflateBlock;
	const uint64_t idatLen64 = 2ULL + numBlocks64 * 5ULL + rawTotal64 + 4ULL;
	if (idatLen64 > std::numeric_limits<uint32_t>::max()) return false;
	const size_t rowBytes = static_cast<size_t>(rowBytes64);

	HANDLE file = CreateFileW(
		path.c_str(), GENERIC_WRITE, 0, nullptr, CREATE_ALWAYS, FILE_ATTRIBUTE_NORMAL, nullptr);
	if (file == INVALID_HANDLE_VALUE) return false;

	auto fail = [&]() {
		CloseHandle(file);
		DeleteFileW(path.c_str());
		return false;
	};

	static constexpr uint8_t kPngSig[8] = { 0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A };
	static constexpr uint8_t kIhdrType[4] = { 'I', 'H', 'D', 'R' };
	static constexpr uint8_t kIdatType[4] = { 'I', 'D', 'A', 'T' };
	static constexpr uint8_t kIendType[4] = { 'I', 'E', 'N', 'D' };
	static constexpr uint8_t kZlibHeader[2] = { 0x78, 0x01 };

	uint8_t ihdr[13]{};
	WriteBe32(ihdr, width);
	WriteBe32(ihdr + 4, height);
	ihdr[8] = 8; // 8-bit RGBA
	ihdr[9] = 6;
	if (!WriteAll(file, kPngSig, sizeof(kPngSig))
			|| !WriteChunk(file, kIhdrType, ihdr, sizeof(ihdr))) {
		return fail();
	}

	uint8_t idatLenBytes[4];
	WriteBe32(idatLenBytes, static_cast<uint32_t>(idatLen64));
	if (!WriteAll(file, idatLenBytes, 4) || !WriteAll(file, kIdatType, 4)) return fail();

	uint32_t idatCrc = UpdateCrc32(0xFFFFFFFFU, kIdatType, 4);
	uint32_t adlerA = 1, adlerB = 0;
	const auto emitIdat = [&](const uint8_t *buf, size_t len) -> bool {
		if (!WriteAll(file, buf, len)) return false;
		idatCrc = UpdateCrc32(idatCrc, buf, len);
		return true;
	};

	// Stored deflate in zlib wrapper (0x78, 0x01 satisfies FCHECK % 31 == 0).
	if (!emitIdat(kZlibHeader, sizeof(kZlibHeader))) return fail();

	std::vector<uint8_t> block(kMaxDeflateBlock);
	size_t blockFill = 0;
	uint64_t remainingRaw = rawTotal64;

	const auto flushBlock = [&]() -> bool {
		if (blockFill == 0) return true;
		const uint16_t len16 = static_cast<uint16_t>(blockFill);
		const uint16_t nlen16 = static_cast<uint16_t>(~len16);
		uint8_t hdr[5] = {
			static_cast<uint8_t>(remainingRaw == blockFill ? 0x01 : 0x00),
			static_cast<uint8_t>(len16 & 0xFFU),
			static_cast<uint8_t>((len16 >> 8) & 0xFFU),
			static_cast<uint8_t>(nlen16 & 0xFFU),
			static_cast<uint8_t>((nlen16 >> 8) & 0xFFU),
		};
		if (!emitIdat(hdr, sizeof(hdr)) || !emitIdat(block.data(), blockFill)) return false;
		UpdateAdler32(adlerA, adlerB, block.data(), blockFill);
		remainingRaw -= blockFill;
		blockFill = 0;
		return true;
	};

	const auto pushRaw = [&](const uint8_t *src, size_t len) -> bool {
		while (len > 0) {
			const size_t take = std::min(kMaxDeflateBlock - blockFill, len);
			std::memcpy(block.data() + blockFill, src, take);
			blockFill += take;
			src += take;
			len -= take;
			if (blockFill == kMaxDeflateBlock && !flushBlock()) return false;
		}
		return true;
	};

	const uint8_t filterNone = 0;
	for (uint32_t y = 0; y < height; ++y) {
		const uint8_t *row = rgba + static_cast<size_t>(y) * static_cast<size_t>(strideBytes);
		if (!pushRaw(&filterNone, 1) || !pushRaw(row, rowBytes)) return fail();
	}
	if (!flushBlock()) return fail();

	uint8_t trailer[4];
	WriteBe32(trailer, (adlerB << 16) | adlerA);
	if (!emitIdat(trailer, sizeof(trailer))) return fail();
	WriteBe32(trailer, idatCrc ^ 0xFFFFFFFFU);
	if (!WriteAll(file, trailer, sizeof(trailer))
			|| !WriteChunk(file, kIendType, nullptr, 0)) {
		return fail();
	}
	CloseHandle(file);
	return true;
}

bool WriteDibToPngFile(const std::wstring &path, const void *dibData, size_t dibSize) {
	if (path.empty() || !dibData || dibSize < sizeof(BITMAPINFOHEADER)) return false;
	const auto *bytes = static_cast<const uint8_t*>(dibData);
	BITMAPINFOHEADER bih{};
	std::memcpy(&bih, bytes, sizeof(bih));

	if (bih.biSize < sizeof(BITMAPINFOHEADER) || bih.biSize > dibSize
			|| bih.biPlanes != 1 || bih.biWidth <= 0
			|| bih.biWidth > static_cast<LONG>(kMaxPngDimension)
			|| bih.biHeight == 0 || bih.biHeight == std::numeric_limits<LONG>::min()) {
		return false;
	}
	const bool topDown = (bih.biHeight < 0);
	const int64_t absHeight64 = topDown
		? -static_cast<int64_t>(bih.biHeight)
		: static_cast<int64_t>(bih.biHeight);
	if (absHeight64 > static_cast<int64_t>(kMaxPngDimension)) return false;
	const uint32_t width = static_cast<uint32_t>(bih.biWidth);
	const uint32_t height = static_cast<uint32_t>(absHeight64);
	if ((bih.biBitCount != 24 && bih.biBitCount != 32)
			|| (bih.biCompression != BI_RGB && bih.biCompression != BI_BITFIELDS)
			|| (bih.biCompression == BI_BITFIELDS && bih.biBitCount != 32)) {
		return false;
	}

	size_t pixelOffset = bih.biSize;
	uint32_t rMask = 0, gMask = 0, bMask = 0, aMask = 0;
	if (bih.biCompression == BI_BITFIELDS) {
		if (bih.biSize == sizeof(BITMAPINFOHEADER)) {
			if (pixelOffset + 12 > dibSize) return false;
			std::memcpy(&rMask, bytes + pixelOffset, 4);
			std::memcpy(&gMask, bytes + pixelOffset + 4, 4);
			std::memcpy(&bMask, bytes + pixelOffset + 8, 4);
			pixelOffset += 12;
		} else if (bih.biSize >= sizeof(BITMAPINFOHEADER) + 12) {
			// BITMAPV4HEADER / BITMAPV5HEADER store masks at offsets 40..55.
			std::memcpy(&rMask, bytes + sizeof(BITMAPINFOHEADER), 4);
			std::memcpy(&gMask, bytes + sizeof(BITMAPINFOHEADER) + 4, 4);
			std::memcpy(&bMask, bytes + sizeof(BITMAPINFOHEADER) + 8, 4);
			if (bih.biSize >= sizeof(BITMAPINFOHEADER) + 16) {
				std::memcpy(&aMask, bytes + sizeof(BITMAPINFOHEADER) + 12, 4);
			}
		} else {
			return false;
		}
	}
	if (bih.biClrUsed > 0) {
		// Some 32bpp BI_BITFIELDS writers count the 3 header masks in biClrUsed.
		const bool biClrUsedIsMasks = (bih.biCompression == BI_BITFIELDS)
			&& (bih.biSize == sizeof(BITMAPINFOHEADER))
			&& (bih.biClrUsed == 3);
		if (!biClrUsedIsMasks) {
			const uint64_t paletteBytes = static_cast<uint64_t>(bih.biClrUsed) * 4ULL;
			if (paletteBytes > dibSize - pixelOffset) return false;
			pixelOffset += static_cast<size_t>(paletteBytes);
		}
	}

	const uint64_t srcRowBytes64 =
		((static_cast<uint64_t>(width) * bih.biBitCount + 31ULL) / 32ULL) * 4ULL;
	if (srcRowBytes64 == 0) return false;
	const uint64_t pixelBytes64 = srcRowBytes64 * static_cast<uint64_t>(height);

	if (bih.biSize >= sizeof(BITMAPV5HEADER)) {
		BITMAPV5HEADER bv5{};
		std::memcpy(&bv5, bytes, sizeof(bv5));
		// Explicit hex avoids -Wmultichar on MinGW's 'MBED'/'LINK' macros.
		constexpr DWORD kProfileEmbedded = 0x4D424544U;
		constexpr DWORD kProfileLinked = 0x4C494E4BU;
		if ((bv5.bV5CSType == kProfileEmbedded
					|| bv5.bV5CSType == kProfileLinked)
				&& bv5.bV5ProfileSize > 0) {
			const uint64_t profOffset = static_cast<uint64_t>(bv5.bV5ProfileData);
			const uint64_t profSize = static_cast<uint64_t>(bv5.bV5ProfileSize);
			if (profOffset < sizeof(BITMAPV5HEADER)
					|| profOffset > dibSize
					|| profSize > dibSize - profOffset) {
				return false;
			}
			const uint64_t profEnd = profOffset + profSize;
			if (profOffset == pixelOffset) {
				pixelOffset = static_cast<size_t>(profEnd);
			} else if (profOffset < pixelOffset) {
				return false;
			} else if (pixelBytes64 > dibSize - pixelOffset
					|| profOffset < pixelOffset + pixelBytes64) {
				return false;
			}
		}
	}
	if (pixelOffset > dibSize
			|| static_cast<uint64_t>(height) > ((dibSize - pixelOffset) / srcRowBytes64)) {
		return false;
	}
	const size_t srcRowBytes = static_cast<size_t>(srcRowBytes64);
	const uint64_t dstRowBytes64 = static_cast<uint64_t>(width) * 4ULL;
	if (static_cast<uint64_t>(height) > (std::numeric_limits<size_t>::max() / dstRowBytes64)) {
		return false;
	}
	const size_t dstRowBytes = static_cast<size_t>(dstRowBytes64);
	const size_t dstTotal = dstRowBytes * static_cast<size_t>(height);

	uint32_t rShift = 0, rMax = 0, gShift = 0, gMax = 0;
	uint32_t bShift = 0, bMax = 0, aShift = 0, aMax = 0;
	if (bih.biCompression == BI_BITFIELDS) {
		if (!ComputeMaskParams(rMask, rShift, rMax)
				|| !ComputeMaskParams(gMask, gShift, gMax)
				|| !ComputeMaskParams(bMask, bShift, bMax)) {
			return false;
		}
		ComputeMaskParams(aMask, aShift, aMax);
	}

	std::vector<uint8_t> rgba;
	try {
		rgba.resize(dstTotal);
	} catch (...) {
		return false;
	}

	const uint8_t *srcBase = bytes + pixelOffset;
	bool anyNonZeroAlpha = false;
	for (uint32_t y = 0; y < height; ++y) {
		const uint32_t srcY = topDown ? y : (height - 1 - y);
		const uint8_t *srcRow = srcBase + static_cast<size_t>(srcY) * srcRowBytes;
		uint8_t *dstRow = rgba.data() + static_cast<size_t>(y) * dstRowBytes;
		if (bih.biBitCount == 24) {
			for (uint32_t x = 0; x < width; ++x) {
				dstRow[x * 4 + 0] = srcRow[x * 3 + 2];
				dstRow[x * 4 + 1] = srcRow[x * 3 + 1];
				dstRow[x * 4 + 2] = srcRow[x * 3 + 0];
				dstRow[x * 4 + 3] = 255;
			}
			anyNonZeroAlpha = true;
		} else if (bih.biCompression == BI_RGB) {
			for (uint32_t x = 0; x < width; ++x) {
				const uint8_t a = srcRow[x * 4 + 3];
				if (a != 0) anyNonZeroAlpha = true;
				dstRow[x * 4 + 0] = srcRow[x * 4 + 2];
				dstRow[x * 4 + 1] = srcRow[x * 4 + 1];
				dstRow[x * 4 + 2] = srcRow[x * 4 + 0];
				dstRow[x * 4 + 3] = a;
			}
		} else {
			for (uint32_t x = 0; x < width; ++x) {
				uint32_t px = 0;
				std::memcpy(&px, srcRow + x * 4, 4);
				const uint8_t a = (aMax != 0) ? ExtractMaskedChannel(px, aShift, aMax) : 255;
				if (a != 0) anyNonZeroAlpha = true;
				dstRow[x * 4 + 0] = ExtractMaskedChannel(px, rShift, rMax);
				dstRow[x * 4 + 1] = ExtractMaskedChannel(px, gShift, gMax);
				dstRow[x * 4 + 2] = ExtractMaskedChannel(px, bShift, bMax);
				dstRow[x * 4 + 3] = a;
			}
		}
	}

	// GDI/clipboard XRGB sources frequently leave every alpha byte zeroed.
	if (!anyNonZeroAlpha) {
		for (size_t i = 3; i < dstTotal; i += 4) rgba[i] = 255;
	}
	return WriteRgbaToPngFile(path, rgba.data(), width, height, static_cast<uint32_t>(dstRowBytes));
}

} // namespace FlutterBridge
