import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'coin_hud.dart';
import 'shop.dart';
import 'ui.dart';
import 'wallet.dart';
import 'play.dart';

const starters = {
  'Everyday': ['Keys', 'Wallet', 'Phone', 'Water bottle'],
  'Office': ['Laptop', 'Charger', 'Badge', 'Notebook'],
  'Gym': ['Trainers', 'Towel', 'Water bottle', 'Change of clothes'],
};
Map kit(String name, List<String> items) => {
  'id': uid(),
  'name': name,
  'items': [
    for (final (i, x) in items.indexed) {'id': '$i', 'name': x, 'ok': false},
  ],
};
Future<void> initialize(Wallet w) async {
  if (w.groups.isEmpty) {
    await w.change((s, l) {
      for (final e in starters.entries) {
        l.add(kit(e.key, e.value)..['id'] = e.key);
      }
    });
  }
}

Map current(Wallet w) =>
    w.groups.where((k) => k['id'] == w.selected).firstOrNull ?? w.groups.first;
List<Map> entries(Map k) => List<Map>.from(k['items']);
Future<void> toggle(Wallet w, String id) => w.change((s, l) {
  final row = l
      .firstWhere((k) => k['id'] == current(w)['id'])['items']
      .firstWhere((i) => i['id'] == id);
  row['ok'] = !row['ok'];
});
Future<bool> depart(Wallet w) => w.change((s, l) {
  final k = l.firstWhere((k) => k['id'] == current(w)['id']);
  final items = entries(k);
  if (items.isEmpty || items.any((i) => !i['ok'])) return false;
  if (k['last'] != w.today) {
    w.reward(s);
    k['last'] = w.today;
  }
  s['app.history'] = [
    {
      'name': k['name'],
      'time': DateTime.now().toIso8601String(),
      'items': items.map((e) => e['name']).toList(),
    },
    ...s['app.history'] ?? [],
  ].take(300).toList();
  for (final x in items) {
    x['ok'] = false;
  }
  return true;
});

class Home extends StatefulWidget {
  final Wallet w;
  final Play p;
  const Home(this.w, this.p, {super.key});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  Wallet get w => widget.w;
  Future<String?> ask(String title, String initial) {
    String name = initial;
    return form<String>(
      context,
      title,
      (c, set) => Column(
        children: [
          input('Name', initial, (v) => set(() => name = v)),
          FilledButton(
            onPressed: name.trim().isEmpty
                ? null
                : () => Navigator.pop(c, name.trim()),
            child: const Text('Save'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Cancel'),
          ),
        ],
      ),
    );
  }

  Future<void> changeItem([Map? entry]) async {
    final name = await ask(
      entry == null ? 'Add essential' : 'Edit essential',
      entry?['name'] ?? '',
    );
    if (name == null) return;
    await w.change((s, l) {
      final items = l.firstWhere((x) => x['id'] == current(w)['id'])['items'];
      if (entry == null) {
        items.add({'id': uid(), 'name': name, 'ok': false});
      } else {
        final row = items.firstWhere((e) => e['id'] == entry['id']);
        row['name'] = name;
        row['ok'] = false;
      }
    });
  }

  Future<void> manage() async {
    final result = await form<String>(
      context,
      'My kits',
      (c, set) => Column(
        children: [
          for (final k in w.groups)
            ListTile(
              leading: Icon(
                k['id'] == current(w)['id']
                    ? Icons.radio_button_checked
                    : Icons.radio_button_unchecked,
              ),
              title: Text(k['name']),
              subtitle: Text("${entries(k).length} essentials"),
              onTap: () => Navigator.pop(c, 'select:${k['id']}'),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: 'Rename',
                    icon: const Icon(Icons.edit_outlined),
                    onPressed: () => Navigator.pop(c, 'rename:${k['id']}'),
                  ),
                  if (w.groups.length > 1)
                    IconButton(
                      tooltip: 'Delete kit',
                      onPressed: () => Navigator.pop(c, 'delete:${k['id']}'),
                      icon: const Icon(Icons.delete_outline),
                    ),
                ],
              ),
            ),
          FilledButton.icon(
            onPressed: () => Navigator.pop(c, 'new:'),
            icon: const Icon(Icons.add),
            label: const Text('New kit'),
          ),
        ],
      ),
    );
    if (!mounted || result == null) return;
    final id = result.split(':').last;
    switch (result.split(':').first) {
      case 'select':
        await w.select(id);
      case 'delete':
        if (await confirm(context, 'Delete this kit?')) await w.remove(id);
      case 'new':
        final name = await ask('New kit', '');
        if (name != null) {
          final k = kit(name, []);
          await w.change((s, l) {
            l.add(k);
            s['selected'] = k['id'];
          });
        }
      case 'rename':
        final next = await ask(
          'Rename kit',
          w.groups.firstWhere((e) => e['id'] == id)['name'],
        );
        if (next != null) {
          await w.change(
            (s, l) => l.firstWhere((e) => e['id'] == id)['name'] = next,
          );
        }
    }
  }

  Future<void> history() async {
    final records = List<Map>.from(w.value('history') ?? []);
    final clear = await form<bool>(
      context,
      'Departures',
      (c, set) => Column(
        children: [
          if (records.isEmpty)
            const Text('Finish a check to save your first departure.'),
          for (final m in records)
            ExpansionTile(
              title: Text(m['name']),
              subtitle: Text(
                "${shortDate(c, m['time'])}  •  ${TimeOfDay.fromDateTime(DateTime.parse(m['time'])).format(c)}",
              ),
              children: [Text(m['items'].join(' · ')), gap],
            ),
          if (records.isNotEmpty)
            TextButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Clear history'),
            ),
        ],
      ),
    );
    if (mounted &&
        clear == true &&
        await confirm(context, 'Clear departure history?')) {
      await w.save('history', []);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (w.groups.isEmpty) return const Scaffold(body: SizedBox.shrink());
    final active = current(w), items = entries(active);
    final missing = items.where((x) => !x['ok']).toList();
    final sorted = w.active(Item.toolA)
        ? [...missing, ...items.where((e) => e['ok'])]
        : items;
    final ready = missing.isEmpty && items.isNotEmpty;
    final front = w.mark(const Color(0xfff3c175));
    final ratio = items.isEmpty ? 0.0 : 1 - missing.length / items.length;
    return Scaffold(
      backgroundColor: w.surface(const Color(0xfff7f3e7)),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 6,
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.meeting_room_outlined, color: w.tone),
                      space,
                      Expanded(
                        child: Text('ExitKit', style: txt(25, w.tone, 980)),
                      ),
                      IconButton(
                        tooltip: 'History',
                        onPressed: history,
                        icon: const Icon(Icons.history),
                      ),
                      space,
                      CoinButton(w, () => openShop(context, w, widget.p)),
                    ],
                  ),
                ),
                Expanded(
                  child: ListView(
                    padding: pad,
                    children: [
                      Material(
                        color: w.tone,
                        borderRadius: BorderRadius.circular(22),
                        child: InkWell(
                          onTap: manage,
                          borderRadius: BorderRadius.circular(22),
                          child: Padding(
                            padding: const EdgeInsets.all(18),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'CHANGE KIT  ▾',
                                        style: txt(
                                          11,
                                          Colors.white70,
                                        ).copyWith(letterSpacing: 2),
                                      ),
                                      Text(
                                        active['name'],
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontFamily: 'serif',
                                          fontSize: 28,
                                        ),
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      gap,
                                      Text(
                                        ready
                                            ? 'All set!'
                                            : items.isEmpty
                                            ? 'Add an essential'
                                            : '${missing.length} left to check',
                                        style: txt(15, Colors.white),
                                      ),
                                      if (w.active(Item.toolB))
                                        Text(
                                          '${(ratio * 100).round()}%',
                                          style: txt(16, Colors.white),
                                        ),
                                      const SizedBox(height: 8),
                                      LinearProgressIndicator(
                                        value: ratio,
                                        color: front,
                                        backgroundColor: Colors.white24,
                                      ),
                                    ],
                                  ),
                                ),
                                space,
                                SizedBox(
                                  width: 88,
                                  height: 128,
                                  child: CustomPaint(
                                    painter: Door(front, ratio),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      titleRow(
                        'Essentials',
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (w.active(Item.toolC))
                              IconButton(
                                tooltip: 'Copy missing',
                                onPressed: missing.isEmpty
                                    ? null
                                    : () {
                                        Clipboard.setData(
                                          ClipboardData(
                                            text: missing
                                                .map((m) => m['name'])
                                                .join('\n'),
                                          ),
                                        );
                                        toast(context, 'Copied missing items');
                                      },
                                icon: const Icon(Icons.copy),
                              ),
                            IconButton(
                              tooltip: 'Add item',
                              onPressed: changeItem,
                              icon: const Icon(Icons.add_circle_outline),
                            ),
                          ],
                        ),
                      ),
                      for (final x in sorted) ...[
                        const Divider(height: 1),
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          onTap: () => toggle(w, x['id']),
                          leading: Icon(
                            x['ok']
                                ? Icons.check_circle
                                : Icons.circle_outlined,
                            size: 29,
                            color: w.tone,
                          ),
                          title: Text(
                            x['name'],
                            style: txt(18, x['ok'] ? mist : ink, 750).copyWith(
                              decoration: x['ok']
                                  ? TextDecoration.lineThrough
                                  : null,
                            ),
                          ),
                          trailing: PopupMenuButton<String>(
                            onSelected: (value) async {
                              if (value == 'edit') {
                                await changeItem(x);
                              } else if (await confirm(
                                context,
                                'Remove item?',
                              )) {
                                await w.change((s, l) {
                                  l
                                      .firstWhere(
                                        (e) => e['id'] == active['id'],
                                      )['items']
                                      .removeWhere((e) => e['id'] == x['id']);
                                });
                              }
                            },
                            itemBuilder: (_) => const [
                              PopupMenuItem(value: 'edit', child: Text('Edit')),
                              PopupMenuItem(
                                value: 'delete',
                                child: Text('Remove'),
                              ),
                            ],
                          ),
                        ),
                      ],
                      TextButton.icon(
                        onPressed: changeItem,
                        icon: const Icon(Icons.add),
                        label: const Text('Add essential'),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      IconButton(
                        tooltip: 'Clear checks',
                        onPressed: ratio == 0
                            ? null
                            : () => w.change((s, l) {
                                for (final item in entries(
                                  l.firstWhere((e) => e['id'] == active['id']),
                                )) {
                                  item['ok'] = false;
                                }
                              }),
                        icon: const Icon(Icons.refresh),
                      ),
                      space,
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: !ready
                              ? null
                              : () async {
                                  if (await depart(w) && context.mounted) {
                                    toast(
                                      context,
                                      'Departure saved. Ready for your next trip.',
                                    );
                                  }
                                },
                          icon: const Icon(Icons.arrow_outward),
                          label: const Text('Finish check'),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class Door extends CustomPainter {
  final Color keyColor;
  final double ratio;
  Door(this.keyColor, this.ratio);
  @override
  void paint(Canvas c, Size s) {
    final p = Paint()..color = const Color(0xffc7dbc3);
    c.drawRRect(
      RRect.fromRectAndCorners(
        const Rect.fromLTWH(7, 2, 78, 122),
        topLeft: const Radius.circular(39),
        topRight: const Radius.circular(39),
      ),
      p,
    );
    c.drawCircle(const Offset(46, 40), 25, p..color = const Color(0xff234d42));
    c.drawRect(
      const Rect.fromLTWH(16, 68, 60, 48),
      p..color = const Color(0xff97bea2),
    );
    c.save();
    c.translate(44, 46);
    c.rotate(-.62 + ratio * 1.5);
    p
      ..color = keyColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 8;
    c.drawCircle(Offset.zero, 13, p);
    c.drawLine(const Offset(0, 12), const Offset(0, 53), p);
    c.drawLine(const Offset(0, 48), const Offset(13, 48), p);
    c.drawLine(const Offset(0, 36), const Offset(10, 36), p);
    c.restore();
  }

  @override
  bool shouldRepaint(Door old) =>
      ratio != old.ratio || keyColor != old.keyColor;
}
