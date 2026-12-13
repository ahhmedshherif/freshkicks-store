import 'dart:async';
import 'dart:convert';
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:onesignal_flutter/onesignal_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:video_player/video_player.dart';

import 'catalog.dart';
import 'offer_reminders.dart';
import 'storefront.dart';

const pushId = String.fromEnvironment(
  'ONESIGNAL_APP_ID',
  defaultValue: '72621ec2-fcb2-4f85-acfc-fa4fbc568251',
);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  runApp(Freshkicks(prefs: prefs));
}

class Freshkicks extends StatefulWidget {
  const Freshkicks({required this.prefs, super.key});
  final SharedPreferences prefs;

  @override
  State<Freshkicks> createState() => _FreshkicksState();
}

class _FreshkicksState extends State<Freshkicks> {
  final webKey = GlobalKey<StorefrontState>();
  final location = ValueNotifier<Uri?>(store);
  final saved = <Uri, Product>{};
  final offers = OfferReminders();
  bool offersReady = false;
  bool offersBusy = false;

  bool get offersEnabled => widget.prefs.getBool('dailyOffers') ?? false;
  final titles = ['Store', 'Explore', 'Saved', 'Bag', 'Settings'];
  bool splash = true;
  bool pushBusy = false;
  int tab = kDebugMode && const bool.fromEnvironment('CAPTURE_SETTINGS')
      ? 4
      : 0;
  Uri current = store;
  ThemeMode theme = ThemeMode.system;

  @override
  void initState() {
    super.initState();
    theme = ThemeMode.values.firstWhere(
      (value) => value.name == widget.prefs.getString('theme'),
      orElse: () => ThemeMode.system,
    );
    for (final row in widget.prefs.getStringList('saved') ?? <String>[]) {
      try {
        final item = Product.fromJson(jsonDecode(row) as Map<String, dynamic>);
        if (isStore(item.url)) saved[item.url] = item;
      } on Exception {
        // Ignore entries from an unreadable local cache.
      } on Error {
        // Ignore entries with an obsolete schema.
      }
    }
    unawaited(startOfferReminders());
    if (pushId.isNotEmpty) {
      unawaited(startPush());
    }
  }

  Future<void> startOfferReminders() async {
    try {
      final launchedFromOffers = await offers.initialize(() {
        if (mounted && offersEnabled) open(offersPage);
      });
      if (!mounted) return;
      if (launchedFromOffers && offersEnabled) open(offersPage);
      setState(() => offersReady = true);
    } on PlatformException {
      // Browsing remains available if local notifications cannot initialize.
    }
  }

  Future<void> changeOfferReminders(bool enabled) async {
    setState(() => offersBusy = true);
    try {
      if (enabled) {
        if (!await offers.requestPermission()) {
          messenger.currentState?.showSnackBar(
            const SnackBar(
              content: Text(
                'Allow notifications in your device settings to receive reminders.',
              ),
            ),
          );
          return;
        }
        await offers.schedule();
      } else {
        await offers.cancel();
      }
      await widget.prefs.setBool('dailyOffers', enabled);
    } on PlatformException {
      messenger.currentState?.showSnackBar(
        const SnackBar(
          content: Text('Could not change offer reminders. Try again.'),
        ),
      );
    } finally {
      if (mounted) setState(() => offersBusy = false);
    }
  }

  Future<void> startPush() async {
    try {
      await OneSignal.consentRequired(true);
      if (!mounted) return;
      await OneSignal.initialize(pushId);
      if (!mounted) return;
      OneSignal.Notifications.addClickListener(onNotification);
      if (pushAllowed) await OneSignal.consentGiven(true);
      if (mounted) setState(() => pushReady = true);
    } on PlatformException {
      // Shopping continues if the notification service cannot initialize.
    }
  }

  bool pushReady = false;

  bool get pushAllowed => widget.prefs.getBool('pushAllowed') ?? false;

  void onNotification(OSNotificationClickEvent event) {
    final value = event.notification.additionalData?['url'];
    final url = value is String ? Uri.tryParse(value) : null;
    if (url != null && isStore(url) && !isAccount(url)) open(url);
  }

  Future<void> changePush(bool enabled) async {
    setState(() => pushBusy = true);
    try {
      if (enabled) {
        await OneSignal.consentGiven(true);
        final granted = await OneSignal.Notifications.requestPermission(true);
        if (granted) {
          await OneSignal.User.pushSubscription.optIn();
        } else {
          await OneSignal.consentGiven(false);
        }
        await widget.prefs.setBool('pushAllowed', granted);
      } else {
        await OneSignal.User.pushSubscription.optOut();
        await widget.prefs.setBool('pushAllowed', false);
        await OneSignal.consentGiven(false);
      }
    } finally {
      if (mounted) setState(() => pushBusy = false);
    }
  }

  @override
  void dispose() {
    if (pushId.isNotEmpty) {
      OneSignal.Notifications.removeClickListener(onNotification);
    }
    location.dispose();
    super.dispose();
  }

  void open(Uri url, {int nextTab = 0}) {
    if (!isStore(url) || isAccount(url)) return;
    setState(() => tab = nextTab);
    if (location.value == url) location.value = null;
    location.value = url;
  }

  void selectTab(int index) {
    if (index == tab && index != 0 && index != 3) return;
    FocusManager.instance.primaryFocus?.unfocus();
    HapticFeedback.selectionClick();
    if (index == 0 || index == 3) {
      open(index == 3 ? cart : store, nextTab: index);
    } else {
      setState(() => tab = index);
    }
  }

  void toggle(Product product) {
    setState(() {
      if (saved.remove(product.url) == null) saved[product.url] = product;
    });
    unawaited(
      widget.prefs.setStringList(
        'saved',
        saved.values.map((item) => jsonEncode(item.toJson())).toList(),
      ),
    );
  }

  Future<void> back() async {
    if (tab == 0 || tab == 3) {
      if (await webKey.currentState?.goBack() == true) return;
      if (!mounted) return;
    }
    if (tab != 0 || current.path.isNotEmpty && current.path != '/') open(store);
  }

  Widget settings() => ListView(
    padding: const EdgeInsets.fromLTRB(14, 6, 14, 112),
    children: [
      Card(
        child: Column(
          children: [
            ListTile(
              leading: const Icon(Icons.contrast),
              title: const Text('Appearance'),
              trailing: DropdownButton<ThemeMode>(
                value: theme,
                onChanged: (value) {
                  if (value == null) return;
                  setState(() => theme = value);
                  unawaited(widget.prefs.setString('theme', value.name));
                },
                items: const [
                  DropdownMenuItem(
                    value: ThemeMode.system,
                    child: Text('System'),
                  ),
                  DropdownMenuItem(
                    value: ThemeMode.light,
                    child: Text('Light'),
                  ),
                  DropdownMenuItem(value: ThemeMode.dark, child: Text('Dark')),
                ],
              ),
            ),
            SwitchListTile(
              secondary: const Icon(Icons.local_offer_outlined),
              title: const Text('Daily offer reminders'),
              subtitle: const Text(
                'Two promotional alerts daily at 1 PM and 8 PM Cairo time',
              ),
              value: offersEnabled,
              onChanged: !offersReady || offersBusy
                  ? null
                  : changeOfferReminders,
            ),
            SwitchListTile(
              secondary: const Icon(Icons.notifications_outlined),
              title: const Text('Push notifications'),
              subtitle: Text(
                pushId.isEmpty
                    ? 'Unavailable in this build'
                    : 'Product drops and store updates',
              ),
              value: pushAllowed,
              onChanged: !pushReady || pushBusy
                  ? null
                  : (enabled) async {
                      try {
                        await changePush(enabled);
                      } catch (_) {
                        if (mounted) {
                          messenger.currentState?.showSnackBar(
                            const SnackBar(
                              content: Text(
                                'Could not change notifications. Try again.',
                              ),
                            ),
                          );
                        }
                      }
                    },
            ),
          ],
        ),
      ),
      Card(
        child: Column(
          children: [
            ListTile(
              leading: const Icon(Icons.privacy_tip_outlined),
              title: const Text('Privacy policy'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => open(privacy),
            ),
            ListTile(
              leading: const Icon(Icons.description_outlined),
              title: const Text('Terms and conditions'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => open(terms),
            ),
            const ListTile(
              title: Text('Customer support'),
              subtitle: Text('Ask about orders, delivery and returns.'),
            ),
            ListTile(
              leading: const Icon(Icons.mail_outline),
              title: const Text('cs@freshkicks-eg.com'),
              onTap: () =>
                  contact(Uri(scheme: 'mailto', path: 'cs@freshkicks-eg.com')),
            ),
            ListTile(
              leading: const Icon(Icons.call_outlined),
              title: const Text('+20 101 220 9390'),
              onTap: () => contact(Uri(scheme: 'tel', path: '+201012209390')),
            ),
          ],
        ),
      ),
    ],
  );

  final messenger = GlobalKey<ScaffoldMessengerState>();

  Future<void> contact(Uri uri) async {
    try {
      if (await launchUrl(uri, mode: LaunchMode.externalApplication)) return;
    } catch (_) {
      // An email or phone application might not be installed.
    }
    messenger.currentState?.showSnackBar(
      const SnackBar(
        content: Text('No app is available to open this contact link.'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Freshkicks Store',
    scaffoldMessengerKey: messenger,
    debugShowCheckedModeBanner: false,
    themeMode: theme,
    theme: ThemeData(colorSchemeSeed: const Color(0xff565d48)),
    darkTheme: ThemeData(
      colorSchemeSeed: const Color(0xffa2ad8b),
      brightness: Brightness.dark,
    ),
    home: Builder(
      builder: (context) {
        final browsing = tab == 0 || tab == 3;
        final topInset = MediaQuery.paddingOf(context).top;
        final nativeBackground = Theme.of(context).brightness == Brightness.dark
            ? const Color(0xff141414)
            : Colors.white;
        final keyboard = MediaQuery.viewInsetsOf(context).bottom > 0;
        return PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop && !splash) unawaited(back());
          },
          child: Scaffold(
            backgroundColor: browsing ? null : nativeBackground,
            body: Stack(
              children: [
                Positioned.fill(
                  top: browsing ? 0 : topInset,
                  left: MediaQuery.paddingOf(context).left,
                  right: MediaQuery.paddingOf(context).right,
                  bottom: browsing && !keyboard
                      ? 82 + MediaQuery.paddingOf(context).bottom
                      : 0,
                  child: IndexedStack(
                    index: browsing
                        ? 0
                        : tab == 4
                        ? 3
                        : tab,
                    children: [
                      Storefront(
                        key: webKey,
                        location: location,
                        topInset: topInset,
                        onLocation: (url) {
                          if (current != url && mounted) {
                            setState(() => current = url);
                          }
                        },
                      ),
                      Catalog(open: open, saved: saved, toggle: toggle),
                      Catalog(
                        open: open,
                        saved: saved,
                        toggle: toggle,
                        showSaved: true,
                      ),
                      settings(),
                    ],
                  ),
                ),
                if (!keyboard)
                  Positioned(
                    left: 12,
                    right: 12,
                    bottom: 8,
                    child: SafeArea(
                      top: false,
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 580),
                          child: Row(
                            children: [
                              if (browsing &&
                                  (tab == 3 ||
                                      current.path.isNotEmpty &&
                                          current.path != '/'))
                                Padding(
                                  padding: const EdgeInsetsDirectional.only(
                                    end: 6,
                                  ),
                                  child: IconButton.filledTonal(
                                    tooltip: 'Back',
                                    onPressed: back,
                                    icon: const BackButtonIcon(),
                                  ),
                                ),
                              Expanded(
                                child: GlassBar(
                                  index: tab,
                                  labels: titles,
                                  onSelect: selectTab,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                if (splash)
                  Positioned.fill(
                    child: Splash(onDone: () => setState(() => splash = false)),
                  ),
              ],
            ),
          ),
        );
      },
    ),
  );
}

class GlassBar extends StatelessWidget {
  const GlassBar({
    required this.index,
    required this.labels,
    required this.onSelect,
    super.key,
  });
  final int index;
  final List<String> labels;
  final ValueChanged<int> onSelect;

  static const icons = [
    Icons.storefront_outlined,
    Icons.search,
    Icons.favorite_border,
    Icons.shopping_bag_outlined,
    Icons.settings_outlined,
  ];

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final reduced = MediaQuery.disableAnimationsOf(context);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(34),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: .14),
                blurRadius: 26,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(34),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
              child: Container(
                height: 66,
                padding: const EdgeInsets.all(5),
                decoration: BoxDecoration(
                  border: Border.all(
                    color: scheme.onSurface.withValues(alpha: .15),
                  ),
                  borderRadius: BorderRadius.circular(34),
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      scheme.surface.withValues(alpha: .94),
                      scheme.surfaceContainerHighest.withValues(alpha: .77),
                    ],
                  ),
                ),
                child: LayoutBuilder(
                  builder: (context, size) {
                    final width = size.maxWidth / labels.length;
                    return Stack(
                      children: [
                        AnimatedPositioned(
                          duration: reduced
                              ? Duration.zero
                              : const Duration(milliseconds: 320),
                          curve: Curves.easeOutCubic,
                          left: width * index + 2,
                          top: 0,
                          bottom: 0,
                          width: width - 4,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: scheme.primaryContainer.withValues(
                                alpha: .92,
                              ),
                              border: Border.all(
                                color: scheme.onPrimaryContainer.withValues(
                                  alpha: .12,
                                ),
                              ),
                              borderRadius: BorderRadius.circular(28),
                            ),
                          ),
                        ),
                        Row(
                          children: List.generate(
                            labels.length,
                            (i) => Expanded(
                              child: Semantics(
                                selected: i == index,
                                button: true,
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(28),
                                  onTap: () => onSelect(i),
                                  child: Center(
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(icons[i], size: 21),
                                        const SizedBox(height: 2),
                                        Text(
                                          labels[i],
                                          style: Theme.of(
                                            context,
                                          ).textTheme.labelSmall,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class Splash extends StatefulWidget {
  const Splash({required this.onDone, super.key});
  final VoidCallback onDone;

  @override
  State<Splash> createState() => _SplashState();
}

class _SplashState extends State<Splash> {
  VideoPlayerController? video;
  Timer? deadline;
  bool started = false;
  bool finished = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (started) return;
    started = true;
    if (MediaQuery.disableAnimationsOf(context)) {
      WidgetsBinding.instance.addPostFrameCallback((_) => finish());
      return;
    }
    deadline = Timer(const Duration(milliseconds: 2850), finish);
    unawaited(play());
  }

  Future<void> play() async {
    final player = VideoPlayerController.asset('assets/splash.mp4');
    video = player;
    try {
      await player.initialize();
      if (!mounted) return;
      await player.setVolume(0);
      if (!mounted) return;
      await player.play();
      if (mounted) setState(() {});
    } catch (_) {
      // The static logo stays visible until the startup deadline.
    }
  }

  void finish() {
    if (!mounted || finished) return;
    finished = true;
    widget.onDone();
  }

  @override
  void dispose() {
    deadline?.cancel();
    video?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: const Color(0xfff4f0e6),
    child: Stack(
      fit: StackFit.expand,
      children: [
        Center(
          child: video?.value.isInitialized == true
              ? AspectRatio(
                  aspectRatio: video!.value.aspectRatio,
                  child: VideoPlayer(video!),
                )
              : Image.asset(
                  'assets/logo.png',
                  width: 130,
                  semanticLabel: 'Freshkicks Store',
                ),
        ),
        Positioned(
          right: 16,
          bottom: 16,
          child: SafeArea(
            child: TextButton(onPressed: finish, child: const Text('Skip')),
          ),
        ),
      ],
    ),
  );
}
