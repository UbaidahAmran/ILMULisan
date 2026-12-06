import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;

import 'exam/agents_page.dart';
import 'exam/home_screen.dart';
import 'exam/progress_screen.dart';
import 'services/api.dart';
import 'theme.dart';

void main() {
  // Debug builds refuse to start on placeholder content: Puan Rohana would
  // literally say "PLACEHOLDER" through TTS. The bank is JSON now, so the
  // raw asset is scanned after binding initialization.
  runApp(const LisanApp());
  assert(() {
    WidgetsFlutterBinding.ensureInitialized();
    rootBundle.loadString('assets/bank/items.json').then((raw) {
      final bad = RegExp('PLACEHOLDER', caseSensitive: false).allMatches(raw).length;
      if (bad > 0) {
        throw StateError(
          'items.json still has $bad PLACEHOLDER string(s). Replace them with '
          'the real SPM content.',
        );
      }
    });
    return true;
  }());
}

class LisanApp extends StatelessWidget {
  const LisanApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Lisan',
      debugShowCheckedModeBanner: false,
      theme: LisanTheme.themeData(),
      home: const _WarmupGate(child: _Shell()),
    );
  }
}

/// Bottom navigation shell: Home, Progress, Agents.
class _Shell extends StatefulWidget {
  const _Shell();

  @override
  State<_Shell> createState() => _ShellState();
}

class _ShellState extends State<_Shell> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final pages = [
      const HomeScreen(),
      const ProgressScreen(),
      const AgentsPage(),
    ];
    return Scaffold(
      body: pages[_tab],
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _tab,
        onTap: (i) => setState(() => _tab = i),
        backgroundColor: LisanTheme.card,
        selectedItemColor: LisanTheme.primary,
        unselectedItemColor: LisanTheme.muted,
        selectedLabelStyle: LisanTheme.label(size: 12, color: LisanTheme.primary),
        unselectedLabelStyle: LisanTheme.label(size: 12),
        items: const [
          BottomNavigationBarItem(icon: Icon(Icons.home_rounded), label: 'Home'),
          BottomNavigationBarItem(icon: Icon(Icons.bar_chart_rounded), label: 'Progress'),
          BottomNavigationBarItem(icon: Icon(Icons.groups_rounded), label: 'Agents'),
        ],
      ),
    );
  }
}

/// Runs GET /health (60 s timeout — Render's free tier may be waking up)
/// before the app opens. Friendly connecting screen; offline still opens.
class _WarmupGate extends StatefulWidget {
  final Widget child;
  const _WarmupGate({required this.child});

  @override
  State<_WarmupGate> createState() => _WarmupGateState();
}

class _WarmupGateState extends State<_WarmupGate> {
  _WarmState _state = _WarmState.connecting;

  @override
  void initState() {
    super.initState();
    Api.warmUp().then((_) {
      if (mounted) setState(() => _state = _WarmState.ready);
    }).catchError((_) {
      if (mounted) setState(() => _state = _WarmState.offline);
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_state == _WarmState.connecting) {
      return Scaffold(
        backgroundColor: LisanTheme.background,
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  color: LisanTheme.primary,
                  borderRadius: BorderRadius.circular(20),
                ),
                alignment: Alignment.center,
                child: Text('L', style: LisanTheme.heading(size: 40, color: LisanTheme.accentYellow)),
              ),
              const SizedBox(height: 20),
              Text('Lisan', style: LisanTheme.heading(size: 30)),
              const SizedBox(height: 6),
              Text('waking up the exam room…', style: LisanTheme.body(size: 13, color: LisanTheme.muted)),
              const SizedBox(height: 24),
              const CircularProgressIndicator(color: LisanTheme.primary),
            ],
          ),
        ),
      );
    }
    if (_state == _WarmState.offline) {
      return Scaffold(
        backgroundColor: LisanTheme.background,
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('📡', style: TextStyle(fontSize: 44)),
                const SizedBox(height: 12),
                Text('Can\'t reach the exam room', style: LisanTheme.heading(size: 20)),
                const SizedBox(height: 6),
                Text(
                  'Check your internet connection — Lisan needs it for the '
                  'speaking test. You can still look around the app.',
                  textAlign: TextAlign.center,
                  style: LisanTheme.body(size: 13, color: LisanTheme.muted),
                ),
                const SizedBox(height: 20),
                ElevatedButton(
                  style: LisanTheme.primaryOnLight(),
                  onPressed: () => setState(() => _state = _WarmState.ready),
                  child: const Text('Continue'),
                ),
              ],
            ),
          ),
        ),
      );
    }
    return widget.child;
  }
}

enum _WarmState { connecting, ready, offline }
