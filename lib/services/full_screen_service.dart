import 'dart:async';
import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';

import 'package:ffi/ffi.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:path_provider/path_provider.dart';
import 'package:win32/win32.dart';

/// Full screen for BillCat's window: no Windows title bar and no taskbar,
/// only BillCat, edge to edge. Esc (when it has nothing else to close) or
/// the top bar's button switches it on and off, and this PC remembers it,
/// so BillCat opens the way it was left.
///
/// It is done the way Windows programs do it: the window drops its frame
/// and covers its whole monitor, which Windows treats as full screen and
/// keeps the taskbar out of the way for. Leaving puts the frame back and
/// the window where it was, at its normal size. Maximising the window
/// (Windows' own box on the title bar) goes full screen as well.
class FullScreenService {
  FullScreenService._();

  static final FullScreenService instance = FullScreenService._();

  /// Whether BillCat is full screen, for the top bar's button.
  final ValueNotifier<bool> isFullScreen = ValueNotifier(false);

  /// Where the window was before it went full screen, to go back to. Kept
  /// for the life of the app.
  final Pointer<WINDOWPLACEMENT> _before = calloc<WINDOWPLACEMENT>();

  bool _switching = false;

  /// The last Esc a screen used itself ([claimEscape]).
  KeyEvent? _claimedEscape;

  /// Goes full screen straight away when BillCat was left that way on this
  /// PC. Called once at startup, before the window first shows, so it never
  /// appears at its normal size first.
  Future<void> init() async {
    if (!Platform.isWindows) return;
    try {
      final flag = await _flagFile();
      if (await flag.exists() && (await flag.readAsString()).trim() == '1') {
        _enter();
      }
    } catch (_) {}
    // Windows' maximise (the title bar's box, a double-click on the title
    // bar, Win+Up, or dragging the window to the top of the screen) goes
    // full screen too. Windows tells only the window itself, so its state
    // is looked at a few times a second.
    Timer.periodic(const Duration(milliseconds: 200), (_) => _onMaximized());
    HardwareKeyboard.instance.addHandler(_escLeaves);
  }

  /// Esc always leaves full screen, wherever the focus is (a text field,
  /// the product grid, nothing at all), unless a dialog or menu is open:
  /// Esc is theirs.
  bool _escLeaves(KeyEvent event) {
    if (event is! KeyDownEvent ||
        event.logicalKey != LogicalKeyboardKey.escape ||
        !isFullScreen.value ||
        _popupOpen()) {
      return false;
    }
    // Used here, so [onUnusedKey] doesn't switch straight back.
    _claimedEscape = event;
    toggle();
    return true;
  }

  /// A dialog, menu or list holds the focus.
  bool _popupOpen() {
    final focused = FocusManager.instance.primaryFocus?.context;
    final route = focused == null ? null : ModalRoute.of(focused);
    return route is PopupRoute || (route != null && !route.isCurrent);
  }

  /// The window was maximised: full screen instead, remembered as the
  /// button would. Leaving gives the normal-size window back (see [_enter]).
  void _onMaximized() {
    if (_switching || isFullScreen.value) return;
    final window = _window();
    if (window == 0 || IsZoomed(window) == 0) return;
    _switching = true;
    try {
      _enter();
      _remember(true).catchError((_) {});
    } catch (_) {
      // A window that won't switch just stays maximised.
    } finally {
      _switching = false;
    }
  }

  /// For a screen that used this Esc itself (Billing clearing its
  /// highlighted product), so it doesn't switch full screen as well.
  void claimEscape(KeyEvent event) => _claimedEscape = event;

  /// Keys nothing inside BillCat used, from a [Focus] around the whole app:
  /// Esc switches full screen. Not while a dialog, menu or list is open
  /// (Esc is theirs, even where they don't close on it), and not when the
  /// screen used it ([claimEscape]).
  KeyEventResult onUnusedKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent ||
        event.logicalKey != LogicalKeyboardKey.escape ||
        identical(event, _claimedEscape)) {
      return KeyEventResult.ignored;
    }
    final focused = FocusManager.instance.primaryFocus?.context;
    final route = focused == null ? null : ModalRoute.of(focused);
    if (route is PopupRoute || (route != null && !route.isCurrent)) {
      return KeyEventResult.ignored;
    }
    toggle();
    return KeyEventResult.handled;
  }

  /// Full screen on or off, remembered for the next start.
  Future<void> toggle() async {
    if (!Platform.isWindows || _switching) return;
    _switching = true;
    try {
      if (isFullScreen.value) {
        await _leave();
      } else {
        _enter();
      }
      await _remember(isFullScreen.value);
    } catch (_) {
      // A window that won't switch just stays as it is.
    } finally {
      _switching = false;
    }
  }

  void _enter() {
    final window = _window();
    if (window == 0) return;
    final monitor = calloc<MONITORINFO>()..ref.cbSize = sizeOf<MONITORINFO>();
    try {
      _before.ref.length = sizeOf<WINDOWPLACEMENT>();
      if (GetWindowPlacement(window, _before) == 0 ||
          GetMonitorInfo(
                MonitorFromWindow(window, MONITOR_DEFAULTTONEAREST),
                monitor,
              ) ==
              0) {
        return;
      }
      // Leaving always gives the normal-size window back, never a maximised
      // one: maximising is how full screen is entered, so it would only go
      // straight back in.
      _before.ref.showCmd = SW_SHOWNORMAL;
      final style = GetWindowLongPtr(window, GWL_STYLE);
      // No longer maximised either (as SDL does it): a window still marked
      // maximised isn't maximised again when [_before] is put back.
      SetWindowLongPtr(
        window,
        GWL_STYLE,
        style & ~(WS_OVERLAPPEDWINDOW | WS_MAXIMIZE),
      );
      final screen = monitor.ref.rcMonitor;
      // Posted, not waited for: the window's own thread resizes Flutter's
      // view, and waits for this thread to draw it at the new size.
      SetWindowPos(
        window,
        HWND_TOP,
        screen.left,
        screen.top,
        screen.right - screen.left,
        screen.bottom - screen.top,
        SWP_NOOWNERZORDER | SWP_FRAMECHANGED | SWP_ASYNCWINDOWPOS,
      );
      isFullScreen.value = true;
    } finally {
      calloc.free(monitor);
    }
  }

  Future<void> _leave() async {
    final window = _window();
    if (window == 0) return;
    final style = GetWindowLongPtr(window, GWL_STYLE);
    SetWindowLongPtr(window, GWL_STYLE, style | WS_OVERLAPPEDWINDOW);
    await _putBack(window, _before.address);
    isFullScreen.value = false;
  }

  /// The window back where it was ([_before], by address), on another
  /// thread for the same reason as in [_enter]: this has no posted form.
  static Future<void> _putBack(int window, int before) => Isolate.run(() {
    SetWindowPlacement(window, Pointer<WINDOWPLACEMENT>.fromAddress(before));
    SetWindowPos(
      window,
      0,
      0,
      0,
      0,
      0,
      SWP_NOMOVE |
          SWP_NOSIZE |
          SWP_NOZORDER |
          SWP_NOOWNERZORDER |
          SWP_FRAMECHANGED,
    );
  });

  /// BillCat's own window: Flutter's runner window titled 'BillCat' that
  /// belongs to this process, or 0 when there is none.
  static int _window() {
    final windowClass = 'FLUTTER_RUNNER_WIN32_WINDOW'.toNativeUtf16();
    final title = 'BillCat'.toNativeUtf16();
    final process = calloc<Uint32>();
    try {
      var window = 0;
      do {
        window = FindWindowEx(0, window, windowClass, title);
        if (window == 0) break;
        GetWindowThreadProcessId(window, process);
      } while (process.value != GetCurrentProcessId());
      return window;
    } finally {
      calloc.free(windowClass);
      calloc.free(title);
      calloc.free(process);
    }
  }

  /// This PC's note of whether BillCat was left full screen, kept beside
  /// its databases.
  static Future<File> _flagFile() async {
    final base = await getApplicationSupportDirectory();
    final sep = Platform.pathSeparator;
    return File('${base.path}${sep}BillCat${sep}full_screen.txt');
  }

  static Future<void> _remember(bool on) async {
    final flag = await _flagFile();
    await flag.parent.create(recursive: true);
    await flag.writeAsString(on ? '1' : '0');
  }
}
