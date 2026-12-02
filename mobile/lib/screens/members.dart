import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data.dart';
import '../models.dart';
import '../ui.dart';
import 'chat.dart';
import 'issues.dart';
import 'task.dart';
import 'me.dart';

/// Opens someone's profile; your own name opens the Me page (with your account buttons).
void openMember(BuildContext context, String id) => Navigator.push(
    context, MaterialPageRoute(builder: (_) => id == myUid ? const MePage() : MemberProfilePage(memberId: id)));

/// Your avatar at the top right of every tab: opens the Me page from anywhere.
class MeButton extends StatelessWidget {
  const MeButton({super.key});
  @override
  Widget build(BuildContext context) {
    final me = AppData.instance.member(myUid);
    return IconButton(
      tooltip: 'Me',
      icon: Avatar(id: myUid, name: me?.name ?? '?', size: 30),
      onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const MePage())),
    );
  }
}

class MembersPage extends StatefulWidget {
  const MembersPage({super.key});
  @override
  State<MembersPage> createState() => _MembersPageState();
}

class _MembersPageState extends State<MembersPage> {
  final _filter = TextEditingController();

  @override
  Widget build(BuildContext context) =>
      ListenableBuilder(listenable: AppData.instance, builder: (context, _) => _build(context));

  Widget _build(BuildContext context) {
    final d = AppData.instance;
    final q = _filter.text.trim().toLowerCase();
    final list = d.members.where((m) => q.isEmpty || '${m.name} ${m.email} ${m.phone}'.toLowerCase().contains(q)).toList();
    return Scaffold(
      appBar: AppBar(title: Text('Members (${d.members.length})'), actions: const [MeButton()]),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: TextField(
            controller: _filter,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Find a member', isDense: true),
          ),
        ),
        Expanded(
          child: ListView.builder(
            itemCount: list.length,
            itemBuilder: (_, n) {
              final m = list[n];
              final open = d.liveTasks.where((t) => t.assigneeId == m.id && !t.finished).length;
              return ListTile(
                leading: Avatar(id: m.id, name: m.name),
                title: Text(m.id == myUid ? '${m.name} (you)' : m.name),
                subtitle: Text(m.email),
                trailing: Text('$open open', style: const TextStyle(fontSize: 12)),
                onTap: () => openMember(context, m.id),
              );
            },
          ),
        ),
      ]),
    );
  }
}

/// Name, email and phone with call / text / email buttons.
class ContactRows extends StatelessWidget {
  final Member member;
  const ContactRows({super.key, required this.member});

  @override
  Widget build(BuildContext context) {
    final digits = member.phone.replaceAll(RegExp(r'[^\d+]'), '');
    return Column(children: [
      ListTile(
        leading: const Icon(Icons.email_outlined),
        title: SelectableText(member.email),
        trailing: IconButton(tooltip: 'Send email', icon: const Icon(Icons.send), onPressed: () => launchUrl(Uri(scheme: 'mailto', path: member.email))),
      ),
      if (member.phone.isNotEmpty)
        ListTile(
          leading: const Icon(Icons.phone_outlined),
          title: SelectableText(member.phone),
          trailing: Row(mainAxisSize: MainAxisSize.min, children: [
            IconButton(tooltip: 'Text', icon: const Icon(Icons.sms_outlined), onPressed: () => launchUrl(Uri(scheme: 'sms', path: digits))),
            IconButton(tooltip: 'Call', icon: const Icon(Icons.call), onPressed: () => launchUrl(Uri(scheme: 'tel', path: digits))),
          ]),
        ),
    ]);
  }
}

class MemberProfilePage extends StatelessWidget {
  final String memberId;
  const MemberProfilePage({super.key, required this.memberId});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AppData.instance,
      builder: (context, _) {
        final d = AppData.instance;
        final m = d.member(memberId);
        if (m == null) return Scaffold(appBar: AppBar(), body: const EmptyNote('This person is no longer a member.'));
        final issues = d.issues.where((i) => i.ownerId == m.id).toList();
        final tasks = d.liveTasks.where((t) => t.assigneeId == m.id).toList()..sort(bySoonestDue);
        final first = firstName(m.name);
        return Scaffold(
          appBar: AppBar(title: Text(m.name)),
          body: ListView(padding: const EdgeInsets.only(bottom: 24), children: [
            const SizedBox(height: 16),
            Center(child: Avatar(id: m.id, name: m.name, size: 88)),
            const SizedBox(height: 8),
            Center(child: Text(m.name, style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800))),
            if (m.id != myUid)
              Center(
                child: FilledButton.icon(
                  onPressed: () => startConversation(context, m.id),
                  icon: const Icon(Icons.chat_bubble_outline),
                  label: const Text('Message'),
                ),
              ),
            ContactRows(member: m),
            SectionTitle("$first's tasks", trailing: Text('${tasks.length}')),
            if (tasks.isEmpty) EmptyNote('$first has no tasks right now.'),
            for (final t in tasks) TaskTile(task: t, showAssignee: false, onTap: () => openTask(context, t.id)),
            SectionTitle("$first's issues", trailing: Text('${issues.length}')),
            if (issues.isEmpty) EmptyNote("$first hasn't started an issue."),
            for (final i in issues) IssueCard(issue: i),
          ]),
        );
      },
    );
  }
}
