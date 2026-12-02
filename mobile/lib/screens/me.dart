import 'package:flutter/material.dart';

import '../data.dart';
import '../firebase_options.dart';
import '../models.dart';
import '../ui.dart';
import 'issues.dart';
import 'members.dart';
import 'task.dart';

class MePage extends StatelessWidget {
  const MePage({super.key});

  @override
  Widget build(BuildContext context) =>
      // Opened on top of the tabs, so it listens for data changes itself.
      ListenableBuilder(listenable: AppData.instance, builder: (context, _) => _build(context));

  Widget _build(BuildContext context) {
    final d = AppData.instance;
    final me = d.member(myUid);
    if (me == null) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    final myIssues = d.issues.where((i) => i.ownerId == myUid).toList();
    final myTasks = d.liveTasks.where((t) => t.assigneeId == myUid).toList()..sort(bySoonestDue);

    return Scaffold(
      appBar: AppBar(title: const Text('Me')),
      body: ListView(padding: const EdgeInsets.only(bottom: 32), children: [
        const SizedBox(height: 16),
        Center(child: Avatar(id: me.id, name: me.name, size: 96)),
        const SizedBox(height: 8),
        Center(child: Text('Hi, ${firstName(me.name)}.', style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w800))),
        Center(child: Text('Thanks for pitching in with $communityName.')),
        const SizedBox(height: 8),
        Center(
          child: FilledButton.tonal(
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => EditProfilePage(member: me))),
            child: const Text('Edit profile'),
          ),
        ),
        ContactRows(member: me),
        // Account actions right under your details, so you don't have to scroll past your tasks.
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: Wrap(alignment: WrapAlignment.center, spacing: 12, runSpacing: 8, children: [
            OutlinedButton.icon(onPressed: () => leaveApp(context, auth.signOut), icon: const Icon(Icons.logout), label: const Text('Log out')),
            const _DeleteAccountButton(),
          ]),
        ),
        const SectionTitle('My tasks'),
        if (myTasks.isEmpty) const EmptyNote('Nothing on your plate.'),
        for (final t in myTasks) TaskTile(task: t, showAssignee: false, onTap: () => openTask(context, t.id)),
        const SectionTitle('My issues'),
        if (myIssues.isEmpty) const EmptyNote("You haven't started an issue yet."),
        for (final i in myIssues) IssueCard(issue: i),
      ]),
    );
  }
}

/// Red button, then an "are you sure" dialog that also asks for the password, so it can't happen by accident.
class _DeleteAccountButton extends StatelessWidget {
  const _DeleteAccountButton();

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return FilledButton(
      style: FilledButton.styleFrom(backgroundColor: cs.error, foregroundColor: cs.onError),
      onPressed: () => showDialog(context: context, builder: (_) => const _DeleteAccountDialog()),
      child: const Text('Delete account'),
    );
  }
}

class _DeleteAccountDialog extends StatefulWidget {
  const _DeleteAccountDialog();
  @override
  State<_DeleteAccountDialog> createState() => _DeleteAccountDialogState();
}

class _DeleteAccountDialogState extends State<_DeleteAccountDialog> {
  final _password = TextEditingController();
  bool _busy = false;
  String? _error;

  Future<void> _delete() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await deleteMyAccount(_password.text);
      // The login is gone: close this dialog and the Me screen so the log-in page shows.
      if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
    } catch (e) {
      final msg = friendlyError(e);
      if (mounted) setState(() => _error = msg == wrongLogin ? "That password isn't right. Try again." : msg);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final held = AppData.instance.tasks.where((t) => t.assigneeId == myUid && !t.finished).length;
    final cs = Theme.of(context).colorScheme;
    return AlertDialog(
      title: const Text('Are you sure you want to delete your account?'),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text("This can't be undone. Your profile and login are deleted."
              "${held > 0 ? ' Your $held unfinished ${held == 1 ? 'task goes' : 'tasks go'} back to Unclaimed.' : ''}"
              ' Issues you started and comments you wrote stay, under "A former member".'),
          const SizedBox(height: 12),
          TextField(
            controller: _password,
            obscureText: true,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(labelText: 'Enter your password to confirm'),
          ),
          ErrorNote(_error),
        ]),
      ),
      actions: [
        TextButton(onPressed: _busy ? null : () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: cs.error, foregroundColor: cs.onError),
          onPressed: _busy || _password.text.isEmpty ? null : _delete,
          child: Text(_busy ? 'Deleting…' : 'Delete account'),
        ),
      ],
    );
  }
}

class EditProfilePage extends StatefulWidget {
  final Member member;
  const EditProfilePage({super.key, required this.member});
  @override
  State<EditProfilePage> createState() => _EditProfilePageState();
}

class _EditProfilePageState extends State<EditProfilePage> {
  late final _name = TextEditingController(text: widget.member.name);
  late final _phone = TextEditingController(text: widget.member.phone);
  bool _busy = false;
  String? _error;

  Future<void> _save() async {
    final phone = formatPhone(_phone.text);
    if (_name.text.trim().isEmpty) return setState(() => _error = 'Enter your name.');
    if (!validPhone(phone)) return setState(() => _error = 'Enter a 10-digit phone number.');
    setState(() => _busy = true);
    try {
      await updateMember(name: _name.text.trim(), phone: phone);
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Edit profile')),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          TextField(controller: _name, maxLength: 80, textCapitalization: TextCapitalization.words, decoration: const InputDecoration(labelText: 'Name')),
          const SizedBox(height: 8),
          TextField(controller: _phone, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'Phone', hintText: '(555) 123-4567')),
          const SizedBox(height: 8),
          Text('Email: ${widget.member.email}'),
          ErrorNote(_error),
          const SizedBox(height: 16),
          FilledButton(onPressed: _busy ? null : _save, child: Text(_busy ? 'Saving…' : 'Save')),
        ]),
      );
}

/// Close any screens opened on top of the tabs (like Me), then run [action] (e.g. log out),
/// so the log-in page isn't hidden underneath them.
Future<void> leaveApp(BuildContext context, Future<void> Function() action) async {
  Navigator.of(context).popUntil((r) => r.isFirst);
  await action();
}
