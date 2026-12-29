import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import '../../features/director_ref/providers/director_ref_notifier.dart';
import '../../features/gallery/providers/gallery_notifier.dart';
import '../../features/generation/providers/generation_notifier.dart';
import '../../features/text_gen/providers/text_gen_notifier.dart';
import '../../features/tools/canvas/providers/canvas_notifier.dart';
import '../../features/tools/cascade/providers/cascade_notifier.dart';
import '../../features/tools/director_tools/providers/director_tools_notifier.dart';
import '../../features/tools/enhance/providers/enhance_notifier.dart';
import '../../features/tools/img2img/providers/img2img_notifier.dart';
import '../../features/vibe_transfer/providers/vibe_transfer_notifier.dart';
import '../providers/reference_library_notifier.dart';
import '../services/preferences_service.dart';
import '../services/reference_library_service.dart';
import '../utils/save_result.dart';
import '../utils/tag_suggestion_helper.dart';
import '../utils/timestamp_utils.dart';

/// One set of everything a person works with: the main screen's prompts,
/// image, characters and references, and the tools' sessions.
class Workspace {
  final DirectorRefNotifier directorRef;
  final VibeTransferNotifier vibeTransfer;
  final ReferenceLibraryNotifier referenceLibrary;
  final DirectorToolsNotifier directorTools;
  final EnhanceNotifier enhance;
  final TextGenNotifier textGen;
  final GenerationNotifier generation;
  final CascadeNotifier cascade;
  final Img2ImgNotifier img2img;
  final CanvasNotifier canvas;

  Workspace._({
    required this.directorRef,
    required this.vibeTransfer,
    required this.referenceLibrary,
    required this.directorTools,
    required this.enhance,
    required this.textGen,
    required this.generation,
    required this.cascade,
    required this.img2img,
    required this.canvas,
  });

  factory Workspace.of(BuildContext context) => Workspace._(
        directorRef: context.read(),
        vibeTransfer: context.read(),
        referenceLibrary: context.read(),
        directorTools: context.read(),
        enhance: context.read(),
        textGen: context.read(),
        generation: context.read(),
        cascade: context.read(),
        img2img: context.read(),
        canvas: context.read(),
      );

  /// A blank one for Guest Mode. It lives in memory only.
  factory Workspace.guest(Workspace owner, PreferencesService prefs) {
    final guest = Workspace._(
      // Without prefs: the last strength / fidelity used stay the user's.
      directorRef: DirectorRefNotifier()
        ..setDefaults(
          strength: owner.directorRef.defaultStrength,
          fidelity: owner.directorRef.defaultFidelity,
        ),
      vibeTransfer: VibeTransferNotifier(),
      referenceLibrary: ReferenceLibraryNotifier(_NoReferenceStorage()),
      directorTools: DirectorToolsNotifier(),
      enhance: EnhanceNotifier(),
      textGen: TextGenNotifier(),
      generation: GenerationNotifier.guest(owner.generation),
      cascade: CascadeNotifier.inMemory(prefs: prefs),
      img2img: Img2ImgNotifier(),
      canvas: CanvasNotifier(),
    );
    guest.generation
      ..updateDirectorRefNotifier(guest.directorRef)
      ..updateVibeTransferNotifier(guest.vibeTransfer)
      ..updateDirectorToolsNotifier(guest.directorTools)
      ..updateEnhanceNotifier(guest.enhance)
      ..updateTextGenNotifier(guest.textGen);
    return guest;
  }
}

class _NoReferenceStorage implements ReferenceLibraryStorage {
  @override
  Future<ReferenceLibrary> load() async => ReferenceLibrary();

  @override
  Future<void> save(ReferenceLibrary library) async {}
}

/// Shows a second, blank [Workspace] below itself while Guest Mode is on.
///
/// The user's own notifiers are neither cleared nor copied, only no longer the
/// ones the screens find. So nothing can be lost by turning Guest Mode on, a
/// job that is running finishes on the side it was started on, and the saved
/// session is only ever written by, and restored into, the user's own
/// workspace, also when the app starts with Guest Mode on.
///
/// Belongs below the app's providers and above the navigator, so that pages
/// already open are switched too.
class GuestWorkspaceHost extends StatefulWidget {
  final GuestRouteObserver routes;
  final Widget child;

  const GuestWorkspaceHost({
    super.key,
    required this.routes,
    required this.child,
  });

  @override
  State<GuestWorkspaceHost> createState() => _GuestWorkspaceHostState();
}

class _GuestWorkspaceHostState extends State<GuestWorkspaceHost> {
  late final GalleryNotifier _gallery;
  late final Workspace _owner;
  Workspace? _guest;

  @override
  void initState() {
    super.initState();
    _gallery = context.read<GalleryNotifier>();
    _owner = Workspace.of(context);
    if (_gallery.demoMode) _guest = _newGuest();
    TagSuggestionHelper.hiddenByGuestMode = _gallery.demoMode;
    _gallery.addListener(_sync);
  }

  @override
  void dispose() {
    _gallery.removeListener(_sync);
    TagSuggestionHelper.hiddenByGuestMode = false;
    super.dispose();
  }

  Workspace _newGuest() =>
      Workspace.guest(_owner, context.read<PreferencesService>());

  void _sync() {
    final guest = _guest;
    if (_gallery.demoMode == (guest != null)) return;
    TagSuggestionHelper.hiddenByGuestMode = _gallery.demoMode;
    // Pages opened before the switch still show the other side.
    widget.routes.closeCoveredPages();
    if (guest == null) {
      _owner.generation.clearTagSuggestions();
      // Guests may close the app at any moment.
      _owner.generation.flushSession();
      setState(() => _guest = _newGuest());
    } else {
      setState(() => _guest = null);
      _retire(guest);
    }
  }

  /// The guest's jobs that are still running can no longer be seen: their
  /// images go to the gallery (like every new image, not on the Guest List).
  /// The notifiers are not disposed, since those jobs still report to them.
  void _retire(Workspace guest) {
    guest.generation.retireGuestWorkspace();
    // With auto-save on the Enhance and Director Tools editors save a finished
    // job themselves, also when they are closed. Not a second time here.
    // In a browser they don't, and this download is the only way to keep it.
    if (autoSavesResults(guest.generation.state.autoSaveImages)) return;
    final enhance = guest.enhance;
    _saveWhenDone(enhance, 'ENH_${generateTimestamp()}.png',
        isBusy: () => enhance.isProcessing,
        result: () => enhance.resultBytes,
        source: enhance.sourceImageBytes);
    final tools = guest.directorTools;
    _saveWhenDone(tools, 'DT_guest_${generateTimestamp()}.png',
        isBusy: () => tools.isProcessing,
        result: () => tools.resultBytes,
        source: tools.sourceImageBytes);
  }

  void _saveWhenDone(
    ChangeNotifier job,
    String filename, {
    required bool Function() isBusy,
    required Uint8List? Function() result,
    required Uint8List? source,
  }) {
    if (!isBusy()) return;
    late final VoidCallback listener;
    listener = () {
      if (isBusy()) return;
      job.removeListener(listener);
      final bytes = result();
      if (bytes == null) return;
      unawaited(saveOrShowError(
          mounted ? widget.routes.navigator?.context : null,
          () => _gallery.saveMLResultWithMetadata(bytes, filename,
              sourceBytes: source)));
    };
    job.addListener(listener);
  }

  @override
  Widget build(BuildContext context) {
    // The same providers in both cases, so the pages below keep their state.
    final w = _guest ?? _owner;
    return MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: w.directorRef),
        ChangeNotifierProvider.value(value: w.vibeTransfer),
        ChangeNotifierProvider.value(value: w.referenceLibrary),
        ChangeNotifierProvider.value(value: w.directorTools),
        ChangeNotifierProvider.value(value: w.enhance),
        ChangeNotifierProvider.value(value: w.textGen),
        ChangeNotifierProvider.value(value: w.generation),
        ChangeNotifierProvider.value(value: w.cascade),
        ChangeNotifierProvider.value(value: w.img2img),
        ChangeNotifierProvider.value(value: w.canvas),
      ],
      child: widget.child,
    );
  }
}

/// Rebuilds [builder]'s page from scratch when the workspace is switched, so
/// nothing typed or shown there is carried over.
class PerWorkspace extends StatelessWidget {
  final Widget Function(Key key) builder;

  const PerWorkspace({super.key, required this.builder});

  @override
  Widget build(BuildContext context) => builder(ObjectKey(
      context.select<GenerationNotifier, GenerationNotifier>((n) => n)));
}

/// Knows which pages are open, so that those behind the current one can be
/// closed when Guest Mode is switched.
class GuestRouteObserver extends NavigatorObserver {
  final List<Route<dynamic>> _open = [];

  /// Closes every page except the first and the one on top (Settings, where
  /// Guest Mode is switched). Going back must not lead to, say, a private
  /// image that was open underneath.
  void closeCoveredPages() {
    if (_open.length < 3) return;
    for (final route in _open.sublist(1, _open.length - 1)) {
      navigator?.removeRoute(route);
    }
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _open.add(route);

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _open.remove(route);

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _open.remove(route);

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    final i = oldRoute == null ? -1 : _open.indexOf(oldRoute);
    if (i < 0) {
      if (newRoute != null) _open.add(newRoute);
    } else if (newRoute == null) {
      _open.removeAt(i);
    } else {
      _open[i] = newRoute;
    }
  }
}
