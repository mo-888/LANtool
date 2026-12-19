import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'ui/design.dart';
import 'ui/shell.dart';

void main() => runApp(const LanToolApp());

class LanToolApp extends StatelessWidget {
  const LanToolApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'LANtool',
    debugShowCheckedModeBanner: false,
    theme: appTheme(),
    scrollBehavior: const LanToolScrollBehavior(),
    locale: const Locale('zh', 'CN'),
    supportedLocales: const [Locale('zh', 'CN')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    home: const AppShell(),
  );
}
