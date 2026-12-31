import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'browse.dart';
import 'edit.dart';
import 'home.dart';
import 'memory.dart';
import 'remind.dart';
import 'store.dart';
import 'theme.dart';

final navKey = GlobalKey<NavigatorState>();

void openPayload(String p) {
  final c = navKey.currentContext;
  if (c == null) return;
  if (p.startsWith('mem:')) push(c, MemoryPage(day: p.substring(4), autoplay: store.flag('vid', true)));
  if (p.startsWith('new:')) push(c, EditPage(entry: draft(today)));
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  Object? error;
  try {
    await store.open();
  } catch (e) {
    error = e;
  }
  runApp(MyMyApp(error: error));
  if (error != null) return;
  try {
    final p = await Remind.init(openPayload);
    store.onChanged = Remind.later;
    Remind.later();
    if (p != null) WidgetsBinding.instance.addPostFrameCallback((_) => openPayload(p));
  } catch (e) {
    debugPrint('Không đặt được lời nhắc: $e');
  }
}

class MyMyApp extends StatelessWidget {
  const MyMyApp({super.key, this.error});
  final Object? error;
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'MyMy',
    navigatorKey: navKey,
    debugShowCheckedModeBanner: false,
    theme: buildTheme(),
    locale: const Locale('vi'),
    supportedLocales: const [Locale('vi')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    home: error == null
        ? const Shell()
        : Scaffold(
            body: Center(child: Empty('MyMy chưa mở được dữ liệu. Đừng gỡ app, vì dữ liệu vẫn còn trong máy.\n\n$error')),
          ),
  );
}

class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> with WidgetsBindingObserver {
  int tab = 0;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    // Qua ngày mới thì "hôm nay" và thẻ kỉ niệm phải đổi theo.
    if (s == AppLifecycleState.resumed) setState(() {});
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: tab == 0,
    onPopInvokedWithResult: (did, _) {
      if (!did) setState(() => tab = 0);
    },
    child: ListenableBuilder(
      listenable: store,
      builder: (context, _) => Scaffold(
        body: IndexedStack(index: tab, children: [HomePage(day: today), const CalendarPage(), const PhotosPage(), const TagsPage()]),
        floatingActionButton: FloatingActionButton(
          backgroundColor: pink,
          foregroundColor: Colors.white,
          shape: const CircleBorder(),
          tooltip: 'Viết bài mới',
          onPressed: () => push(context, EditPage(entry: draft(today))),
          child: const Icon(Icons.add, size: 30),
        ),
        bottomNavigationBar: NavigationBar(
          backgroundColor: paper,
          selectedIndex: tab,
          onDestinationSelected: (i) => setState(() => tab = i),
          destinations: const [
            NavigationDestination(icon: Icon(Icons.auto_stories_outlined), selectedIcon: Icon(Icons.auto_stories), label: 'Nhật ký'),
            NavigationDestination(icon: Icon(Icons.calendar_month_outlined), selectedIcon: Icon(Icons.calendar_month), label: 'Lịch'),
            NavigationDestination(icon: Icon(Icons.photo_outlined), selectedIcon: Icon(Icons.photo), label: 'Ảnh'),
            NavigationDestination(icon: Icon(Icons.sell_outlined), selectedIcon: Icon(Icons.sell), label: 'Tag'),
          ],
        ),
      ),
    ),
  );
}
