import 'package:flutter/material.dart';

import 'exam/agents_page.dart';
import 'exam/exam_room_screen.dart';
import 'services/api.dart';

void main() {
  runApp(const LisanApp());
}

class LisanApp extends StatelessWidget {
  const LisanApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Lisan',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF0B7A75)),
        useMaterial3: true,
      ),
      home: const _WarmupGate(child: ExamStartScreen()),
      routes: {
        '/agents': (context) => const AgentsPage(),
      },
    );
  }
}

/// Runs GET /health (60 s timeout — Render's free tier may be waking up)
/// before the app opens. Shows a friendly connecting screen; if the backend
/// can't be reached, the app still opens and shows its state inline.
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
      return const Scaffold(
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(),
              SizedBox(height: 16),
              Text('Lisan', style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
              SizedBox(height: 4),
              Text(
                'waking up the exam room…',
                style: TextStyle(color: Colors.grey),
              ),
            ],
          ),
        ),
      );
    }
    if (_state == _WarmState.offline) {
      return Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('📡', style: TextStyle(fontSize: 40)),
                const SizedBox(height: 8),
                const Text(
                  'Can\'t reach the exam room',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Check your internet connection — Lisan needs it for the '
                  'speaking test. You can still look around the app.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.grey),
                ),
                const SizedBox(height: 16),
                FilledButton(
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
