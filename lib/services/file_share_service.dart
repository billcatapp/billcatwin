import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data' show Endian;

import 'package:url_launcher/url_launcher.dart';
import 'package:win32/win32.dart';

/// Hands a saved file to WhatsApp or to e-mail, the two ways a shop sends
/// its GST record to the accountant. Windows lets no program attach a file
/// to a WhatsApp chat itself, so the file is put on the clipboard (as a
/// file, the way Explorer's Copy does) for Ctrl+V in the chat. E-mail opens a new
/// mail in Gmail, with the file on the clipboard for it the same way.
class FileShareService {
  FileShareService._();

  /// Puts [path] on the clipboard as a file. False when the clipboard
  /// couldn't be had (another program holding it).
  static bool copyFileToClipboard(String path) {
    if (!Platform.isWindows) return false;
    // DROPFILES (20 bytes: offset of the names, a point, two flags) then
    // the path in UTF-16 and two zero characters to end the list.
    final units = path.codeUnits;
    final size = 20 + (units.length + 2) * 2;
    final memory = GlobalAlloc(GMEM_MOVEABLE, size);
    if (memory.address == 0) return false;
    final data = GlobalLock(memory).cast<Uint8>();
    if (data.address == 0) {
      GlobalFree(memory);
      return false;
    }
    final bytes = data.asTypedList(size)..fillRange(0, size, 0);
    final header = bytes.buffer.asByteData(bytes.offsetInBytes, 20);
    header.setUint32(0, 20, Endian.little); // the names start after this
    header.setUint32(16, 1, Endian.little); // names are UTF-16
    for (var i = 0; i < units.length; i++) {
      bytes[20 + i * 2] = units[i] & 0xff;
      bytes[21 + i * 2] = units[i] >> 8;
    }
    GlobalUnlock(memory);
    if (OpenClipboard(NULL) == 0) {
      GlobalFree(memory);
      return false;
    }
    try {
      EmptyClipboard();
      if (SetClipboardData(CF_HDROP, memory.address) == 0) {
        GlobalFree(memory);
        return false;
      }
      // The clipboard owns the memory from here.
      return true;
    } finally {
      CloseClipboard();
    }
  }

  /// Copies [path] and opens WhatsApp: the desktop app when installed,
  /// else WhatsApp Web. The caller says to press Ctrl+V in the chat.
  static Future<bool> shareToWhatsApp(String path) async {
    final copied = copyFileToClipboard(path);
    var opened = false;
    try {
      opened = await launchUrl(Uri.parse('whatsapp://'));
    } catch (_) {}
    if (!opened) {
      try {
        await launchUrl(
          Uri.parse('https://web.whatsapp.com/'),
          mode: LaunchMode.externalApplication,
        );
      } catch (_) {}
    }
    return copied;
  }

  /// A new mail in Gmail, in the browser, with [subject] and [body] filled
  /// in. A web page can't be handed a file, so [path] is copied for Ctrl+V
  /// in the mail, and its folder opens with it selected, to drag it in
  /// instead. False when the file couldn't be copied.
  static Future<bool> shareByGmail(
    String path, {
    required String subject,
    required String body,
  }) async {
    final copied = copyFileToClipboard(path);
    final gmail = Uri.https('mail.google.com', '/mail/', {
      'view': 'cm',
      'fs': '1',
      'su': subject,
      'body': body,
    });
    try {
      await launchUrl(gmail, mode: LaunchMode.externalApplication);
    } catch (_) {}
    try {
      await Process.start('explorer.exe', ['/select,', path]);
    } catch (_) {}
    return copied;
  }
}
