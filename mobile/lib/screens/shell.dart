import 'package:flutter/material.dart';

import '../data.dart';
import 'calendar.dart';
import 'chat.dart';
import 'home.dart';
import 'issues.dart';
import 'members.dart';
import 'search.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});
  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AppData.instance,
      builder: (context, _) {
        if (!AppData.instance.loaded) return const Scaffold(body: Center(child: CircularProgressIndicator()));
        // New (non-const) page widgets on every data change, so each tab redraws with fresh data.
        // A const list would make Flutter skip them and show stale lists.
        // ignore: prefer_const_constructors
        final pages = <Widget>[HomePage(), IssuesPage(), CalendarPage(), ChatPage(), SearchPage(), MembersPage()];
        const tabs = [
          (Icons.home_outlined, Icons.home, 'Home'),
          (Icons.assignment_outlined, Icons.assignment, 'Issues'),
          (Icons.calendar_today_outlined, Icons.calendar_today, 'Calendar'),
          (Icons.chat_bubble_outline, Icons.chat_bubble, 'Chat'),
          (Icons.auto_awesome_outlined, Icons.auto_awesome, 'Search'),
          (Icons.people_outline, Icons.people, 'Members'),
        ];
        final body = IndexedStack(index: _tab, children: pages);
        // Wide screens (a browser on a computer, a tablet): side menu instead of bottom tabs.
        if (MediaQuery.sizeOf(context).width >= 720) {
          return Scaffold(
            body: Row(children: [
              NavigationRail(
                selectedIndex: _tab,
                onDestinationSelected: (i) => setState(() => _tab = i),
                labelType: NavigationRailLabelType.all,
                leading: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Icon(Icons.volunteer_activism, color: Theme.of(context).colorScheme.primary, size: 32),
                ),
                destinations: [
                  for (final t in tabs) NavigationRailDestination(icon: Icon(t.$1), selectedIcon: Icon(t.$2), label: Text(t.$3)),
                ],
              ),
              const VerticalDivider(width: 1),
              Expanded(child: body),
            ]),
          );
        }
        return Scaffold(
          body: body,
          bottomNavigationBar: NavigationBar(
            selectedIndex: _tab,
            onDestinationSelected: (i) => setState(() => _tab = i),
            destinations: [
              for (final t in tabs) NavigationDestination(icon: Icon(t.$1), selectedIcon: Icon(t.$2), label: t.$3),
            ],
          ),
        );
      },
    );
  }
}
