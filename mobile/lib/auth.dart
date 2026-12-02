import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import 'data.dart';
import 'firebase_options.dart';
import 'screens/shell.dart';
import 'ui.dart';

/// Decides what to show: log in, "you were removed", "finish your profile", or the app.
class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: auth.authStateChanges(),
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) return const _Loading();
        final user = snap.data;
        if (user == null) {
          AppData.instance.stop();
          return const AuthPage();
        }
        return _SignedIn(key: ValueKey(user.uid), uid: user.uid);
      },
    );
  }
}

class _SignedIn extends StatelessWidget {
  final String uid;
  const _SignedIn({super.key, required this.uid});

  @override
  Widget build(BuildContext context) {
    // A removed person can read their own ban; anyone else gets "doesn't exist" or a refusal.
    return StreamBuilder(
      stream: db.collection('bans').doc(uid).snapshots().handleError((_) {}),
      builder: (context, ban) {
        if (ban.data?.exists == true) return const _Removed();
        return StreamBuilder(
          stream: db.collection('members').doc(uid).snapshots(),
          builder: (context, m) {
            if (!m.hasData) return m.hasError ? _Problem(m.error!) : const _Loading();
            if (m.data!.metadata.isFromCache && !m.data!.exists) return const _Loading();
            if (!m.data!.exists) return const FinishProfilePage();
            AppData.instance.start();
            return const HomeShell();
          },
        );
      },
    );
  }
}

class _Loading extends StatelessWidget {
  const _Loading();
  @override
  Widget build(BuildContext context) => const Scaffold(body: Center(child: CircularProgressIndicator()));
}

class _Problem extends StatelessWidget {
  final Object error;
  const _Problem(this.error);
  @override
  Widget build(BuildContext context) => Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              ErrorNote(friendlyError(error)),
              TextButton(onPressed: () => auth.signOut(), child: const Text('Log out')),
            ]),
          ),
        ),
      );
}

class _Removed extends StatelessWidget {
  const _Removed();
  @override
  Widget build(BuildContext context) => Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text('You were removed.', style: Theme.of(context).textTheme.headlineMedium),
              const SizedBox(height: 12),
              const Text('An admin removed you from the community, so you can no longer use the app. '
                  'If you think this is a mistake, contact the organizers.', textAlign: TextAlign.center),
              const SizedBox(height: 20),
              FilledButton(onPressed: () => auth.signOut(), child: const Text('Log out')),
            ]),
          ),
        ),
      );
}

class AuthPage extends StatefulWidget {
  const AuthPage({super.key});
  @override
  State<AuthPage> createState() => _AuthPageState();
}

class _AuthPageState extends State<AuthPage> {
  bool _signUp = false, _busy = false, _showPassword = false;
  String? _error, _notice;
  final _name = TextEditingController(), _email = TextEditingController(), _phone = TextEditingController(), _password = TextEditingController();

  Future<void> _submit() async {
    setState(() {
      _error = null;
      _notice = null;
    });
    final email = _email.text.trim();
    // Catch the obvious mistakes here, before asking Firebase.
    if (email.isEmpty) return setState(() => _error = 'Enter your email.');
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
      return setState(() => _error = "That doesn't look like an email address. Check it and try again.");
    }
    if (_password.text.isEmpty) return setState(() => _error = 'Enter your password.');
    if (_signUp) {
      final phone = formatPhone(_phone.text);
      if (_name.text.trim().isEmpty) return setState(() => _error = 'Enter your name.');
      if (!validPhone(phone)) return setState(() => _error = 'Enter a 10-digit phone number.');
      if (_password.text.length < 8) return setState(() => _error = 'Use at least 8 characters for your password.');
    }
    setState(() => _busy = true);
    try {
      if (_signUp) {
        final cred = await auth.createUserWithEmailAndPassword(email: email, password: _password.text);
        await saveNewMember(cred.user!.uid, name: _name.text.trim(), phone: formatPhone(_phone.text), email: cred.user!.email!);
      } else {
        await auth.signInWithEmailAndPassword(email: email, password: _password.text);
      }
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _reset() async {
    final email = _email.text.trim();
    if (email.isEmpty) return setState(() => _error = 'Type your email first, then tap "Forgot password".');
    try {
      await auth.sendPasswordResetEmail(email: email);
      setState(() => _notice = 'If $email has an account, a reset link is on its way.');
    } catch (e) {
      setState(() => _error = friendlyError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: AutofillGroup(
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Icon(Icons.volunteer_activism, size: 56, color: Theme.of(context).colorScheme.primary),
                  const SizedBox(height: 12),
                  Text('Many Hands', textAlign: TextAlign.center, style: t.headlineLarge?.copyWith(fontWeight: FontWeight.w800)),
                  Text(communityName, textAlign: TextAlign.center, style: t.titleMedium),
                  const SizedBox(height: 24),
                  SegmentedButton<bool>(
                    segments: const [ButtonSegment(value: false, label: Text('Log in')), ButtonSegment(value: true, label: Text('Sign up'))],
                    selected: {_signUp},
                    onSelectionChanged: (s) => setState(() {
                      _signUp = s.first;
                      _error = null;
                    }),
                  ),
                  const SizedBox(height: 16),
                  if (_signUp) ...[
                    TextField(controller: _name, decoration: const InputDecoration(labelText: 'Your name'), textCapitalization: TextCapitalization.words, autofillHints: const [AutofillHints.name]),
                    const SizedBox(height: 12),
                  ],
                  TextField(controller: _email, decoration: const InputDecoration(labelText: 'Email'), keyboardType: TextInputType.emailAddress, autofillHints: const [AutofillHints.email]),
                  const SizedBox(height: 12),
                  if (_signUp) ...[
                    TextField(controller: _phone, decoration: const InputDecoration(labelText: 'Phone', hintText: '(555) 123-4567'), keyboardType: TextInputType.phone, autofillHints: const [AutofillHints.telephoneNumber]),
                    const SizedBox(height: 12),
                  ],
                  TextField(
                    controller: _password,
                    obscureText: !_showPassword,
                    autofillHints: [_signUp ? AutofillHints.newPassword : AutofillHints.password],
                    onSubmitted: (_) => _submit(),
                    decoration: InputDecoration(
                      labelText: 'Password',
                      suffixIcon: IconButton(
                        tooltip: _showPassword ? 'Hide password' : 'Show password',
                        icon: Icon(_showPassword ? Icons.visibility_off : Icons.visibility),
                        onPressed: () => setState(() => _showPassword = !_showPassword),
                      ),
                    ),
                  ),
                  ErrorNote(_error),
                  if (_notice != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_notice!)),
                  const SizedBox(height: 16),
                  FilledButton(onPressed: _busy ? null : _submit, child: Text(_busy ? 'Please wait…' : (_signUp ? 'Create account' : 'Log in'))),
                  if (!_signUp) TextButton(onPressed: _reset, child: const Text('Forgot password?')),
                  if (_signUp)
                    const Padding(
                      padding: EdgeInsets.only(top: 12),
                      child: Text('Other members will see your name, email and phone. Only you can change them.', textAlign: TextAlign.center),
                    ),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class FinishProfilePage extends StatefulWidget {
  const FinishProfilePage({super.key});
  @override
  State<FinishProfilePage> createState() => _FinishProfilePageState();
}

class _FinishProfilePageState extends State<FinishProfilePage> {
  final _name = TextEditingController(), _phone = TextEditingController();
  String? _error;
  bool _busy = false;

  Future<void> _save() async {
    final phone = formatPhone(_phone.text);
    if (_name.text.trim().isEmpty) return setState(() => _error = 'Enter your name.');
    if (!validPhone(phone)) return setState(() => _error = 'Enter a 10-digit phone number.');
    setState(() => _busy = true);
    try {
      final u = auth.currentUser!;
      await saveNewMember(u.uid, name: _name.text.trim(), phone: phone, email: u.email!);
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: ListView(padding: const EdgeInsets.all(24), children: [
            Text('Almost there.', style: Theme.of(context).textTheme.headlineMedium),
            const Text('Add your name and phone to finish setting up your profile.'),
            const SizedBox(height: 20),
            TextField(controller: _name, decoration: const InputDecoration(labelText: 'Your name'), textCapitalization: TextCapitalization.words),
            const SizedBox(height: 12),
            TextField(controller: _phone, decoration: const InputDecoration(labelText: 'Phone', hintText: '(555) 123-4567'), keyboardType: TextInputType.phone),
            ErrorNote(_error),
            const SizedBox(height: 16),
            FilledButton(onPressed: _busy ? null : _save, child: Text(_busy ? 'Saving…' : 'Save')),
            TextButton(onPressed: () => auth.signOut(), child: const Text('Log out')),
          ]),
        ),
      );
}
