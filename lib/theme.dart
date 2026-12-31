import 'dart:io';

import 'package:flutter/material.dart';

import 'store.dart';

const cream = Color(0xfffbf3e4), paper = Color(0xfffffaf0), sand = Color(0xfff0dfc4), brown = Color(0xff6b4329), deep = Color(0xff3b2417), soft = Color(0xff80614b), pink = Color(0xffd9576b), line = Color(0xffe4cfb0);
const head = TextStyle(fontFamily: 'Mali', fontWeight: FontWeight.w700, color: deep, height: 1.25);

ThemeData buildTheme() {
  final c = ColorScheme.fromSeed(seedColor: brown, brightness: Brightness.light).copyWith(primary: brown, onPrimary: Colors.white, secondary: pink, surface: cream, onSurface: deep, onSurfaceVariant: soft, outline: soft, outlineVariant: line, secondaryContainer: sand, onSecondaryContainer: deep, surfaceContainer: paper, surfaceContainerHigh: paper, surfaceContainerLow: cream);
  return ThemeData(
    useMaterial3: true,
    colorScheme: c,
    fontFamily: 'BeVietnam',
    scaffoldBackgroundColor: cream,
    appBarTheme: AppBarThemeData(backgroundColor: cream, surfaceTintColor: Colors.transparent, foregroundColor: deep, titleTextStyle: head.copyWith(fontSize: 23), centerTitle: false),
    inputDecorationTheme: InputDecorationThemeData(filled: true, fillColor: paper, border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: line)), enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: line))),
    chipTheme: const ChipThemeData(backgroundColor: sand, selectedColor: brown, side: BorderSide.none, shape: StadiumBorder(), showCheckmark: false),
    snackBarTheme: const SnackBarThemeData(backgroundColor: deep, behavior: SnackBarBehavior.floating),
  );
}

void toast(BuildContext c, String m) {
  if (!c.mounted) return;
  ScaffoldMessenger.of(c)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(m, style: const TextStyle(color: Colors.white, fontFamily: 'BeVietnam'))));
}

Future<T?> push<T>(BuildContext c, Widget w) => Navigator.of(c).push<T>(MaterialPageRoute(builder: (_) => w));

class Pic extends StatelessWidget {
  const Pic(this.file, {super.key, this.fit = BoxFit.cover, this.width, this.height, this.cache = 600, this.label});
  final String file;
  final BoxFit fit;
  final double? width, height;
  final int cache;
  final String? label;
  @override
  Widget build(BuildContext context) => Image.file(
    File(store.photoPath(file)),
    fit: fit,
    width: width,
    height: height,
    cacheWidth: cache,
    semanticLabel: label,
    gaplessPlayback: true,
    errorBuilder: (_, _, _) => Container(width: width, height: height, constraints: const BoxConstraints(minHeight: 48), color: sand, alignment: Alignment.center, child: const Icon(Icons.broken_image_outlined, color: soft)),
  );
}

class Rounded extends StatelessWidget {
  const Rounded({super.key, required this.child, this.radius = 14});
  final Widget child;
  final double radius;
  @override
  Widget build(BuildContext context) => ClipRRect(borderRadius: BorderRadius.circular(radius), child: child);
}

class Empty extends StatelessWidget {
  const Empty(this.text, {super.key, this.action, this.onTap});
  final String text;
  final String? action;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 24),
    child: Column(
      children: [
        Text(text, textAlign: TextAlign.center, style: const TextStyle(color: soft, fontSize: 16)),
        if (action != null) Padding(padding: const EdgeInsets.only(top: 14), child: FilledButton(onPressed: onTap, child: Text(action!))),
      ],
    ),
  );
}

/// Chạy việc lâu với hộp chờ; báo lỗi bằng câu dễ hiểu.
Future<T?> busy<T>(BuildContext c, String label, Future<T> Function() job, {ValueNotifier<double>? progress}) async {
  final nav = Navigator.of(c, rootNavigator: true);
  showDialog<void>(
    context: c,
    barrierDismissible: false,
    builder: (_) => PopScope(
      canPop: false,
      child: AlertDialog(
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(label),
            const SizedBox(height: 16),
            progress == null ? const LinearProgressIndicator() : ValueListenableBuilder(valueListenable: progress, builder: (_, v, _) => LinearProgressIndicator(value: v)),
          ],
        ),
      ),
    ),
  );
  try {
    final r = await job();
    nav.pop();
    return r;
  } catch (e) {
    nav.pop();
    if (c.mounted) toast(c, e is FormatException ? e.message : 'Chưa làm được: $e');
    return null;
  }
}
