/*
This file is part of Telegram Desktop,
the official desktop application for the Telegram messaging service.

For license and copyright information please follow this link:
https://github.com/telegramdesktop/tdesktop/blob/master/LEGAL
*/
#include "platform/platform_file_utilities.h"

#ifdef Q_OS_UNIX
#include <sys/stat.h>
#include <unistd.h>
#endif // Q_OS_UNIX

namespace Platform::File {

void UnsafeOpenUrl(const QString &url) {
	Unfused::UnsafeOpenUrl(url);
}

void UnsafeOpenEmailLink(const QString &email) {
	Unfused::UnsafeOpenEmailLink(email);
}

bool UnsafeShowOpenWithDropdown(const QString &filepath) {
	return Unfused::UnsafeShowOpenWithDropdown(filepath);
}

bool UnsafeShowOpenWith(const QString &filepath) {
	return Unfused::UnsafeShowOpenWith(filepath);
}

void UnsafeLaunch(const QString &filepath) {
	Unfused::UnsafeLaunch(filepath);
}

bool IsUnmoved(const QFile &file) {
#ifdef Q_OS_UNIX
	const auto path = QFile::encodeName(file.fileName());
	struct stat opened = {};
	struct stat entry = {};
	return (fstat(file.handle(), &opened) == 0)
		&& (lstat(path.constData(), &entry) == 0)
		&& (opened.st_dev == entry.st_dev)
		&& (opened.st_ino == entry.st_ino);
#else
	// Qt opens without FILE_SHARE_DELETE, so the open file can't be moved.
	return true;
#endif // Q_OS_UNIX
}

void CloseAndRemoveIfUnmoved(QFile &file) {
#ifdef Q_OS_UNIX
	// Unlink before close(), so its flush stays out of the check window.
	if (IsUnmoved(file)) {
		unlink(QFile::encodeName(file.fileName()).constData());
	}
	file.close();
#else
	file.close();
	file.remove();
#endif // Q_OS_UNIX
}

} // namespace Platform::File
