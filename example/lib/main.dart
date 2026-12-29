import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:livechat_sdk_plus/livechat_sdk_plus.dart';

/// Run with `flutter run --dart-define=LIVECHAT_LICENSE=<your license id>`, or
/// enter the license in the app.
const _license = 'LIVECHAT_LICENSE';

void main() => runApp(const MaterialApp(home: HomePage()));

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final _livechat = LivechatSdk();
  final _licenseController = TextEditingController(text: _license);
  final _nameController = TextEditingController(text: 'Flutter Example');
  final _emailController = TextEditingController();
  final _log = <String>[];

  late final StreamSubscription<LivechatEvent> _subscription;
  bool _interceptLinks = false;
  int _unread = 0;

  @override
  void initState() {
    super.initState();
    _subscription = _livechat.events.listen(_onEvent);
  }

  @override
  void dispose() {
    _subscription.cancel();
    _licenseController.dispose();
    _nameController.dispose();
    _emailController.dispose();
    super.dispose();
  }

  /// Only what the chat reports by itself is handled here. The results of the
  /// calls this app makes are handled where they are made, see [_show].
  void _onEvent(LivechatEvent event) {
    switch (event) {
      case LivechatOpened():
        // On Web the customer can reopen a minimized chat.
        setState(() => _unread = 0);
      case LivechatClosed():
        // The customer closed the window, or the app called hide().
        _addLog('Closed');
      case LivechatMessageReceived(:final text, :final isChatVisible):
        if (!isChatVisible) _unread++;
        _addLog('Message: $text');
      case LivechatLinkTapped(:final url):
        _addLog('Link: $url');
      case LivechatError(:final type, :final message):
        _addLog('Error (${type.name}): $message');
      case LivechatFilePickerNotFound():
        _addLog('No file picker on this device');
      // No default: kinds of events added later are simply ignored.
    }
  }

  void _addLog(String line) {
    debugPrint('[livechat] $line');
    setState(() => _log.insert(0, line));
  }

  LivechatCustomerInfo get _customerInfo => LivechatCustomerInfo(
        name: _nameController.text,
        email: _emailController.text.isEmpty ? null : _emailController.text,
        customParams: const {'source': 'flutter example'},
      );

  Future<void> _run(String name, Future<void> Function() action) async {
    try {
      await action();
      if (mounted) _addLog('$name: ok');
    } on PlatformException catch (e) {
      if (mounted) _addLog('$name: ${e.code}, ${e.message}');
    } on ArgumentError catch (e) {
      if (mounted) _addLog('$name: $e');
    }
  }

  Future<void> _show() async {
    final opened = await _livechat.show();
    if (!mounted) return;
    // The call reports the result, no event is needed to know it.
    if (opened) {
      setState(() => _unread = 0);
    } else {
      _addLog('The chat did not open');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('LiveChat example'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Badge.count(
              count: _unread,
              isLabelVisible: _unread > 0,
              child: const Icon(Icons.chat),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            controller: _licenseController,
            decoration: const InputDecoration(labelText: 'License id'),
          ),
          TextField(
            controller: _nameController,
            decoration: const InputDecoration(labelText: 'Name'),
          ),
          TextField(
            controller: _emailController,
            decoration: const InputDecoration(labelText: 'Email'),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Intercept links'),
            value: _interceptLinks,
            onChanged: (value) => setState(() => _interceptLinks = value),
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton(
                onPressed: () => _run(
                  'initialize',
                  () => _livechat.initialize(
                    licenseId: _licenseController.text,
                    customerInfo: _customerInfo,
                    interceptLinks: _interceptLinks,
                  ),
                ),
                child: const Text('Initialize'),
              ),
              FilledButton(
                onPressed: () => _run('show', _show),
                child: const Text('Show'),
              ),
              OutlinedButton(
                onPressed: () => _run('hide', _livechat.hide),
                child: const Text('Hide'),
              ),
              OutlinedButton(
                onPressed: () => _run(
                  'setCustomerInfo',
                  () => _livechat.setCustomerInfo(
                    _customerInfo.copyWith(
                      customParams: {'updated': DateTime.now().toString()},
                    ),
                  ),
                ),
                child: const Text('Update customer'),
              ),
              OutlinedButton(
                onPressed: () => _run('signOut', _livechat.signOut),
                child: const Text('Sign out'),
              ),
            ],
          ),
          const Divider(height: 32),
          for (final line in _log) Text(line),
        ],
      ),
    );
  }
}
