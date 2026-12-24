import 'package:ente_components/ente_components.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

void main() {
  runApp(const PinInputFixtureApp());
}

class PinInputFixtureApp extends StatelessWidget {
  const PinInputFixtureApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ComponentTheme.lightTheme(),
      home: const _PinInputFixturePage(),
    );
  }
}

class _PinInputFixturePage extends StatefulWidget {
  const _PinInputFixturePage();

  @override
  State<_PinInputFixturePage> createState() => _PinInputFixturePageState();
}

class _PinInputFixturePageState extends State<_PinInputFixturePage> {
  final _otpController = TextEditingController(text: '123');
  final _pinController = TextEditingController();
  final _disabledController = TextEditingController(text: '42');
  final _keypadController = TextEditingController(text: '7');
  String _lastCompleted = '-';
  bool _disabled = false;

  @override
  void dispose() {
    _otpController.dispose();
    _pinController.dispose();
    _disabledController.dispose();
    _keypadController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const Text('OTP (prefilled 123)', key: Key('otp-label')),
            const SizedBox(height: 8),
            Center(
              child: PinInputComponent(
                key: const Key('otp'),
                controller: _otpController,
                autofillHints: const [AutofillHints.oneTimeCode],
                semanticLabel: 'One-time code',
                onChanged: (_) => setState(() {}),
                onCompleted: (v) => setState(() => _lastCompleted = v),
              ),
            ),
            const SizedBox(height: 24),
            const Text('Obscured PIN (empty)'),
            const SizedBox(height: 8),
            Center(
              child: PinInputComponent(
                key: const Key('pin'),
                length: 4,
                controller: _pinController,
                obscureText: true,
                onCompleted: (v) => setState(() => _lastCompleted = v),
              ),
            ),
            const SizedBox(height: 24),
            Row(
              children: [
                const Text('Disabled'),
                Switch(
                  value: _disabled,
                  onChanged: (v) => setState(() => _disabled = v),
                ),
              ],
            ),
            Center(
              child: PinInputComponent(
                key: const Key('disabled'),
                length: 4,
                controller: _disabledController,
                isDisabled: _disabled,
              ),
            ),
            const SizedBox(height: 24),
            const Text('Custom keypad (readOnly)'),
            const SizedBox(height: 8),
            Center(
              child: PinInputComponent(
                key: const Key('keypad'),
                length: 4,
                controller: _keypadController,
                useNativeKeyboard: false,
                obscureText: true,
              ),
            ),
            const SizedBox(height: 24),
            Text('Completed: $_lastCompleted', key: const Key('completed')),
            Text('OTP value: ${_otpController.text}'),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              children: [
                OutlinedButton(
                  onPressed: () => Clipboard.setData(
                    const ClipboardData(text: 'Your code is 654 321'),
                  ),
                  child: const Text('Copy "654 321"'),
                ),
                OutlinedButton(
                  onPressed: () => setState(_otpController.clear),
                  child: const Text('Clear OTP'),
                ),
                OutlinedButton(
                  onPressed: () => FocusScope.of(context).unfocus(),
                  child: const Text('Unfocus'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
