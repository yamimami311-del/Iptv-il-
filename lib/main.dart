
import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:http/http.dart' as http;
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

const storage = FlutterSecureStorage();
const accent = Color(0xFF00C9A7);

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  MediaKit.ensureInitialized();

  runApp(MaterialApp(
    debugShowCheckedModeBanner: false,
    title: 'IPTV IL Premium',
    theme: ThemeData(
      brightness: Brightness.dark,
      useMaterial3: true,
      scaffoldBackgroundColor: const Color(0xFF101318),
      colorScheme: ColorScheme.fromSeed(
        seedColor: accent,
        brightness: Brightness.dark,
      ),
    ),
    home: const Login(),
  ));
}

String itemId(dynamic x) =>
    '${x['stream_id'] ?? x['series_id'] ?? x['id']}';

String itemName(dynamic x) =>
    '${x['name'] ?? x['title'] ?? ''}';

String decodeText(dynamic value) {
  final s = '${value ?? ''}';
  try {
    return utf8.decode(base64.decode(s));
  } catch (_) {
    return s;
  }
}

String formatTime(Duration d) {
  final h = d.inHours;
  final m = d.inMinutes.remainder(60);
  final s = d.inSeconds.remainder(60);
  return '$h:${m.toString().padLeft(2, '0')}:'
      '${s.toString().padLeft(2, '0')}';
}

class Api {
  final String host, user, pass;

  Api(this.host, this.user, this.pass);

  Future<dynamic> get(
    String action, [
    Map<String, String> extra = const {},
  ]) async {
    final uri = Uri.parse('$host/player_api.php').replace(
      queryParameters: {
        'username': user,
        'password': pass,
        if (action.isNotEmpty) 'action': action,
        ...extra,
      },
    );

    final r = await http.get(uri).timeout(
      const Duration(seconds: 30),
    );

    if (r.statusCode != 200) {
      throw Exception('HTTP ${r.statusCode}');
    }

    return jsonDecode(r.body);
  }

  String url(String type, String id, String ext) =>
      '$host/$type/${Uri.encodeComponent(user)}/'
      '${Uri.encodeComponent(pass)}/$id.$ext';

  String get key => '$host/$user';
}

class Login extends StatefulWidget {
  const Login({super.key});

  @override
  State<Login> createState() => _Login();
}

class _Login extends State<Login> {
  final host = TextEditingController();
  final user = TextEditingController();
  final pass = TextEditingController();

  bool busy = true;
  bool obscure = true;
  String error = '';

  @override
  void initState() {
    super.initState();
    restore();
  }

  Future<void> restore() async {
    try {
      final s = await storage.read(key: 'account');

      if (s != null) {
        final d = jsonDecode(s);

        host.text = '${d['server']}';
        user.text = '${d['username']}';
        pass.text = '${d['password']}';

        await login();
        return;
      }
    } catch (_) {}

    if (mounted) setState(() => busy = false);
  }

  Future<void> login() async {
    if (!mounted) return;

    setState(() {
      busy = true;
      error = '';
    });

    try {
      var h = host.text.trim()
          .replaceAll(RegExp(r'/+$'), '');

      if (!h.startsWith('http://') &&
          !h.startsWith('https://')) {
        h = 'http://$h';
      }

      final a = Api(
        h,
        user.text.trim(),
        pass.text,
      );

      final d = await a.get('');

      if (d['user_info']['auth'].toString() != '1') {
        throw Exception('Authentication failed');
      }

      await storage.write(
        key: 'account',
        value: jsonEncode({
          'server': h,
          'username': a.user,
          'password': a.pass,
        }),
      );

      if (mounted) {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(
            builder: (_) => Home(a),
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          busy = false;
          error = 'החיבור נכשל. הפרטים השמורים לא נמחקו.';
        });
      }
    }
  }

  @override
  void dispose() {
    host.dispose();
    user.dispose();
    pass.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext c) => Scaffold(
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: busy
              ? const CircularProgressIndicator()
              : ListView(
                  shrinkWrap: true,
                  padding: const EdgeInsets.all(28),
                  children: [
                    const Icon(
                      Icons.live_tv,
                      size: 90,
                      color: accent,
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'IPTV IL',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 42,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const Text(
                      'PREMIUM 4.0',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: accent,
                        letterSpacing: 5,
                      ),
                    ),
                    const SizedBox(height: 32),
                    TextField(
                      controller: host,
                      keyboardType: TextInputType.url,
                      decoration: const InputDecoration(
                        labelText: 'Server URL',
                        prefixIcon: Icon(Icons.dns),
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: user,
                      decoration: const InputDecoration(
                        labelText: 'Username',
                        prefixIcon: Icon(Icons.person),
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: pass,
                      obscureText: obscure,
                      decoration: InputDecoration(
                        labelText: 'Password',
                        prefixIcon: const Icon(Icons.lock),
                        border: const OutlineInputBorder(),
                        suffixIcon: IconButton(
                          onPressed: () => setState(
                            () => obscure = !obscure,
                          ),
                          icon: Icon(obscure
                              ? Icons.visibility
                              : Icons.visibility_off),
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),
                    FilledButton(
                      onPressed: login,
                      child: const Padding(
                        padding: EdgeInsets.all(14),
                        child: Text('התחברות'),
                      ),
                    ),
                    Text(
                      error,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.redAccent,
                      ),
                    ),
                  ],
                ),
        ),
      ),
    ),
  );
}

class Home extends StatelessWidget {
  final Api api;

  const Home(this.api, {super.key});

  Future<void> lastChannel(BuildContext c) async {
    try {
      final p = await SharedPreferences.getInstance();
      final last = p.getString('last_${api.key}_live');

      if (last == null) {
        if (c.mounted) {
          ScaffoldMessenger.of(c).showSnackBar(
            const SnackBar(
              content: Text('אין ערוץ אחרון'),
            ),
          );
        }
        return;
      }

      final items = List.from(
        await api.get('get_live_streams'),
      );

      final hidden = p.getStringList(
        'hidden_${api.key}_live',
      ) ?? [];

      items.removeWhere((x) =>
          hidden.contains('${x['category_id']}'));

      final index = items.indexWhere(
        (x) => itemId(x) == last,
      );

      if (c.mounted && index >= 0) {
        Navigator.push(
          c,
          MaterialPageRoute(
            builder: (_) =>
                Watch(api, 'live', items, index),
          ),
        );
      }
    } catch (_) {
      if (c.mounted) {
        ScaffoldMessenger.of(c).showSnackBar(
          const SnackBar(
            content: Text('טעינת הערוץ נכשלה'),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext c) => Scaffold(
    appBar: AppBar(
      title: const Text('IPTV IL PREMIUM'),
      actions: [
        IconButton(
          tooltip: 'התנתקות',
          icon: const Icon(Icons.logout),
          onPressed: () async {
            await storage.delete(key: 'account');

            if (c.mounted) {
              Navigator.pushReplacement(
                c,
                MaterialPageRoute(
                  builder: (_) => const Login(),
                ),
              );
            }
          },
        ),
      ],
    ),
    body: Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Wrap(
          spacing: 16,
          runSpacing: 16,
          alignment: WrapAlignment.center,
          children: [
            homeTile(
              c, 'ערוצים חיים',
              Icons.live_tv, 'live',
            ),
            homeTile(
              c, 'סרטים',
              Icons.movie, 'vod',
            ),
            homeTile(
              c, 'סדרות',
              Icons.video_library, 'series',
            ),
            SizedBox(
              width: 160,
              height: 140,
              child: Card(
                child: InkWell(
                  onTap: () => lastChannel(c),
                  child: const Column(
                    mainAxisAlignment:
                        MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.history,
                        size: 42,
                        color: accent,
                      ),
                      SizedBox(height: 12),
                      Text('ערוץ אחרון'),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );

  Widget homeTile(
    BuildContext c,
    String title,
    IconData icon,
    String type,
  ) => SizedBox(
    width: 160,
    height: 140,
    child: Card(
      child: InkWell(
        onTap: () => Navigator.push(
          c,
          MaterialPageRoute(
            builder: (_) => Library(api, type, title),
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 42, color: accent),
            const SizedBox(height: 12),
            Text(
              title,
              style: const TextStyle(fontSize: 20),
            ),
          ],
        ),
      ),
    ),
  );
}

class Library extends StatefulWidget {
  final Api api;
  final String type, title;

  const Library(
    this.api,
    this.type,
    this.title, {
    super.key,
  });

  @override
  State<Library> createState() => _Library();
}

class _Library extends State<Library> {
  List cats = [];
  List items = [];

  Set<String> hidden = {};
  Set<String> fav = {};
  Set<String> hiddenItems = {};

  String? selected;
  String query = '';
  String error = '';

  bool busy = true;
  bool onlyFav = false;

  int generation = 0;

  String get key =>
      '${widget.api.key}_${widget.type}';

  @override
  void initState() {
    super.initState();
    init();
  }

  Future<void> init() async {
    try {
      final p = await SharedPreferences.getInstance();

      hidden = (
        p.getStringList('hidden_$key') ?? []
      ).toSet();

      fav = (
        p.getStringList('fav_$key') ?? []
      ).toSet();

      hiddenItems = (
        p.getStringList('hiddenItems_$key') ?? []
      ).toSet();

      cats = List.from(
        await widget.api.get(
          'get_${widget.type}_categories',
        ),
      );

      final order = p.getStringList('order_$key') ?? [];

      int rank(dynamic x) {
        final i = order.indexOf('${x['category_id']}');
        return i < 0 ? order.length : i;
      }

      if (order.isNotEmpty) {
        cats.sort((a, b) => rank(a).compareTo(rank(b)));
      }

      await load();
    } catch (_) {
      if (mounted) {
        setState(() {
          busy = false;
          error = 'טעינת קטגוריות נכשלה';
        });
      }
    }
  }

  Future<void> load() async {
    final g = ++generation;

    if (!mounted) return;

    setState(() {
      busy = true;
      error = '';
    });

    try {
      final r = await widget.api.get(
        widget.type == 'series'
            ? 'get_series'
            : 'get_${widget.type}_streams',
        selected == null
            ? {}
            : {'category_id': selected!},
      );

      if (mounted && g == generation) {
        setState(() {
          items = List.from(r);
          busy = false;
        });
      }
    } catch (_) {
      if (mounted && g == generation) {
        setState(() {
          busy = false;
          error = 'טעינת תוכן נכשלה';
        });
      }
    }
  }

  Future<void> manage() async {
    final copy = Set<String>.from(hidden);
    final ordered = List.from(cats);

    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, update) => AlertDialog(
          title: const Text('ניהול קטגוריות'),
          content: SizedBox(
            width: 450,
            height: 400,
            child: ReorderableListView.builder(
              itemCount: ordered.length,
              onReorder: (oldIndex, newIndex) {
                update(() {
                  if (newIndex > oldIndex) newIndex--;
                  final x = ordered.removeAt(oldIndex);
                  ordered.insert(newIndex, x);
                });
              },
              itemBuilder: (c, i) {
                final x = ordered[i];
                final id = '${x['category_id']}';

                return CheckboxListTile(
                  key: ValueKey(id),
                  title: Text('${x['category_name']}'),
                  value: !copy.contains(id),
                  onChanged: (v) => update(() {
                    if (v == true) {
                      copy.remove(id);
                    } else {
                      copy.add(id);
                    }
                  }),
                );
              },
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('ביטול'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('שמירה'),
            ),
          ],
        ),
      ),
    );

    if (ok != true || !mounted) return;

    setState(() {
      hidden = copy;
      cats = ordered;
      selected = null;
    });

    final p = await SharedPreferences.getInstance();

    await p.setStringList(
      'hidden_$key',
      hidden.toList(),
    );

    await p.setStringList(
      'order_$key',
      cats.map((x) => '${x['category_id']}').toList(),
    );

    await load();
  }

  Future<void> toggle(dynamic x) async {
    setState(() {
      if (!fav.add(itemId(x))) {
        fav.remove(itemId(x));
      }
    });

    final p = await SharedPreferences.getInstance();

    await p.setStringList(
      'fav_$key',
      fav.toList(),
    );
  }

  Future<void> hideItem(dynamic x) async {
    setState(() => hiddenItems.add(itemId(x)));

    final p = await SharedPreferences.getInstance();

    await p.setStringList(
      'hiddenItems_$key',
      hiddenItems.toList(),
    );
  }

  Future<void> restoreHidden() async {
    setState(() => hiddenItems.clear());

    final p = await SharedPreferences.getInstance();

    await p.remove('hiddenItems_$key');
  }

  @override
  Widget build(BuildContext c) {
    final visible = items.where((x) =>
        !hidden.contains('${x['category_id']}') &&
        !hiddenItems.contains(itemId(x)) &&
        (!onlyFav || fav.contains(itemId(x))) &&
        itemName(x).toLowerCase()
            .contains(query.toLowerCase())).toList();

    final wide = MediaQuery.of(c).size.width > 700;

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title),
        actions: [
          IconButton(
            tooltip: 'מועדפים',
            onPressed: () =>
                setState(() => onlyFav = !onlyFav),
            icon: Icon(onlyFav
                ? Icons.favorite
                : Icons.favorite_border),
          ),
          PopupMenuButton<String>(
            onSelected: (v) {
              if (v == 'categories') manage();
              if (v == 'restore') restoreHidden();
              if (v == 'refresh') load();
            },
            itemBuilder: (_) => const [
              PopupMenuItem(
                value: 'categories',
                child: Text('ניהול קטגוריות'),
              ),
              PopupMenuItem(
                value: 'restore',
                child: Text('שחזור תוכן מוסתר'),
              ),
              PopupMenuItem(
                value: 'refresh',
                child: Text('רענון'),
              ),
            ],
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(10),
            child: TextField(
              onChanged: (s) =>
                  setState(() => query = s),
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: 'חיפוש',
                border: OutlineInputBorder(),
              ),
            ),
          ),
          if (!wide)
            SizedBox(
              height: 55,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.all(6),
                children: [
                  categoryChip('הכל', null),
                  for (final x in cats.where((x) =>
                      !hidden.contains(
                        '${x['category_id']}',
                      )))
                    categoryChip(
                      '${x['category_name']}',
                      '${x['category_id']}',
                    ),
                ],
              ),
            ),
          Expanded(
            child: Row(
              children: [
                if (wide)
                  SizedBox(
                    width: 210,
                    child: ListView(
                      children: [
                        ListTile(
                          title: const Text('הכל'),
                          selected: selected == null,
                          onTap: () {
                            selected = null;
                            load();
                          },
                        ),
                        for (final x in cats.where((x) =>
                            !hidden.contains(
                              '${x['category_id']}',
                            )))
                          ListTile(
                            title: Text(
                              '${x['category_name']}',
                            ),
                            selected: selected ==
                                '${x['category_id']}',
                            onTap: () {
                              selected =
                                  '${x['category_id']}';
                              load();
                            },
                          ),
                      ],
                    ),
                  ),
                Expanded(
                  child: busy
                      ? const Center(
                          child: CircularProgressIndicator(),
                        )
                      : error.isNotEmpty
                          ? Center(
                              child: TextButton(
                                onPressed: load,
                                child: Text(error),
                              ),
                            )
                          : visible.isEmpty
                              ? const Center(
                                  child: Text('אין תוכן'),
                                )
                              : ListView.builder(
                                  itemCount: visible.length,
                                  itemBuilder: (c, i) {
                                    final x = visible[i];

                                    final image =
                                        '${x['stream_icon'] ?? x['cover'] ?? ''}';

                                    return Card(
                                      margin:
                                          const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 3,
                                      ),
                                      child: ListTile(
                                        leading:
                                            image.startsWith('http')
                                                ? Image.network(
                                                    image,
                                                    width: 48,
                                                    height: 55,
                                                    fit: BoxFit.contain,
                                                    errorBuilder:
                                                        (_, __, ___) =>
                                                            const Icon(
                                                      Icons.tv,
                                                    ),
                                                  )
                                                : const Icon(
                                                    Icons.play_circle,
                                                    color: accent,
                                                  ),
                                        title: Text(itemName(x)),
                                        trailing: IconButton(
                                          onPressed: () => toggle(x),
                                          icon: Icon(
                                            fav.contains(itemId(x))
                                                ? Icons.favorite
                                                : Icons.favorite_border,
                                            color: fav.contains(itemId(x))
                                                ? accent
                                                : null,
                                          ),
                                        ),
                                        onLongPress: () async {
                                          final ok =
                                              await showDialog<bool>(
                                            context: c,
                                            builder: (d) => AlertDialog(
                                              title: Text(itemName(x)),
                                              content: const Text(
                                                'להסתיר את הפריט?',
                                              ),
                                              actions: [
                                                TextButton(
                                                  onPressed: () =>
                                                      Navigator.pop(d),
                                                  child: const Text('ביטול'),
                                                ),
                                                TextButton(
                                                  onPressed: () =>
                                                      Navigator.pop(d, true),
                                                  child: const Text('הסתרה'),
                                                ),
                                              ],
                                            ),
                                          );

                                          if (ok == true && mounted) {
                                            hideItem(x);
                                          }
                                        },
                                        onTap: () => Navigator.push(
                                          c,
                                          MaterialPageRoute(
                                            builder: (_) =>
                                                widget.type == 'series'
                                                    ? Episodes(widget.api, x)
                                                    : Watch(
                                                        widget.api,
                                                        widget.type,
                                                        visible,
                                                        i,
                                                      ),
                                          ),
                                        ),
                                      ),
                                    );
                                  },
                                ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget categoryChip(String name, String? id) =>
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: ChoiceChip(
          label: Text(name),
          selected: selected == id,
          onSelected: (_) {
            selected = id;
            load();
          },
        ),
      );
}

class Episodes extends StatefulWidget {
  final Api api;
  final dynamic item;

  const Episodes(this.api, this.item, {super.key});

  @override
  State<Episodes> createState() => _Episodes();
}

class _Episodes extends State<Episodes> {
  late final Future<dynamic> data;

  @override
  void initState() {
    super.initState();

    data = widget.api.get('get_series_info', {
      'series_id': '${widget.item['series_id']}',
    });
  }

  @override
  Widget build(BuildContext c) => Scaffold(
    appBar: AppBar(
      title: Text(itemName(widget.item)),
    ),
    body: FutureBuilder<dynamic>(
      future: data,
      builder: (c, s) {
        if (s.hasError) {
          return const Center(
            child: Text('טעינת פרקים נכשלה'),
          );
        }

        if (!s.hasData) {
          return const Center(
            child: CircularProgressIndicator(),
          );
        }

        final e = s.data['episodes'];

        if (e is! Map) {
          return const Center(child: Text('אין פרקים'));
        }

        final info = s.data['info'];
        final seasons = e.keys.toList();

        seasons.sort((a, b) =>
            (int.tryParse('$a') ?? 0).compareTo(
              int.tryParse('$b') ?? 0,
            ));

        final all = <dynamic>[];
        final offsets = <dynamic, int>{};

        for (final season in seasons) {
          offsets[season] = all.length;

          if (e[season] is List) {
            all.addAll(e[season]);
          }
        }

        return ListView(
          children: [
            if (info is Map &&
                '${info['plot'] ?? ''}'.isNotEmpty)
              Padding(
                padding: const EdgeInsets.all(18),
                child: Text('${info['plot']}'),
              ),
            for (final season in seasons)
              if (e[season] is List)
                ExpansionTile(
                  title: Text('עונה $season'),
                  initiallyExpanded:
                      season == seasons.first,
                  children: [
                    for (int i = 0;
                        i < e[season].length;
                        i++)
                      ListTile(
                        leading: const Icon(
                          Icons.play_circle,
                          color: accent,
                        ),
                        title: Text(
                          itemName(e[season][i]),
                        ),
                        onTap: () => Navigator.push(
                          c,
                          MaterialPageRoute(
                            builder: (_) => Watch(
                              widget.api,
                              'series',
                              all,
                              offsets[season]! + i,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
          ],
        );
      },
    ),
  );
}

class Watch extends StatefulWidget {
  final Api api;
  final String type;
  final List items;
  final int start;

  const Watch(
    this.api,
    this.type,
    this.items,
    this.start, {
    super.key,
  });

  @override
  State<Watch> createState() => _Watch();
}

class _Watch extends State<Watch> {
  late final Player player;
  late final VideoController video;
  late int index;

  bool busy = true;
  bool overlay = true;
  bool switching = false;
  bool changing = false;
  bool autoNext = true;
  bool fullscreen = false;

  String error = '';
  List programs = [];

  BoxFit fit = BoxFit.contain;

  Timer? timer, saveTimer, clock;

  StreamSubscription<String>? errors;
  StreamSubscription<bool>? completed;

  int generation = 0;
  double swipe = 0;

  bool get live => widget.type == 'live';

  dynamic get item => widget.items[index];

  String get id => itemId(item);
  String get name => itemName(item);

  String get resumeKey =>
      'resume_${widget.api.key}_${widget.type}_$id';

  @override
  void initState() {
    super.initState();

    index = widget.start;
    player = Player();
    video = VideoController(player);

    errors = player.stream.error.listen((e) {
      if (mounted && !busy && !switching) {
        setState(() => error = 'שגיאת ניגון');
        showInfo();
      }
    });

    completed = player.stream.completed.listen((v) {
      if (v &&
          mounted &&
          !busy &&
          !switching &&
          widget.type == 'series' &&
          autoNext &&
          index < widget.items.length - 1) {
        change(index + 1);
      }
    });

    saveTimer = Timer.periodic(
      const Duration(seconds: 10),
      (_) => save(),
    );

    clock = Timer.periodic(
      const Duration(seconds: 15),
      (_) {
        if (mounted && live) setState(() {});
      },
    );

    open();
  }

  Future<void> save() async {
    if (!live && !busy && error.isEmpty) {
      final k = resumeKey;
      final pos = player.state.position.inSeconds;
      final total = player.state.duration.inSeconds;

      final p = await SharedPreferences.getInstance();

      await p.setInt(
        k,
        total > 0 && pos >= total - 10 ? 0 : pos,
      );
    }
  }

  void showInfo() {
    if (!mounted) return;

    setState(() => overlay = true);
    timer?.cancel();

    timer = Timer(
      const Duration(seconds: 12),
      () {
        if (mounted && !busy && error.isEmpty) {
          setState(() => overlay = false);
        }
      },
    );
  }

  Future<void> open() async {
    if (!mounted || switching) return;

    switching = true;
    final g = ++generation;

    setState(() {
      busy = true;
      error = '';
      programs = [];
    });

    showInfo();

    final type = widget.type == 'vod'
        ? 'movie'
        : widget.type;

    final urls = <String>[
      if ('${item['direct_source'] ?? ''}'
          .startsWith('http'))
        '${item['direct_source']}',
      if (live) ...[
        widget.api.url(type, id, 'ts'),
        widget.api.url(type, id, 'm3u8'),
      ] else
        widget.api.url(
          type,
          id,
          '${item['container_extension'] ?? 'mp4'}',
        ),
    ];

    if (live) loadEpg(g);

    try {
      for (final url in urls.toSet()) {
        if (!mounted || g != generation) return;

        try {
          await player.stop();

          final ready = player.stream.playing
              .firstWhere((v) => v)
              .timeout(const Duration(seconds: 18));

          await Future.wait([
            ready,
            player.open(Media(url), play: true),
          ]).timeout(const Duration(seconds: 22));

          if (!mounted || g != generation) return;

          final p = await SharedPreferences.getInstance();

          if (!live) {
            final pos = p.getInt(resumeKey) ?? 0;

            if (pos > 0 && mounted && g == generation) {
              await player.seek(Duration(seconds: pos));
            }
          }

          if (!mounted || g != generation) return;

          await p.setString(
            'last_${widget.api.key}_${widget.type}',
            id,
          );

          if (mounted && g == generation) {
            setState(() => busy = false);
            showInfo();
          }

          return;
        } catch (_) {}
      }

      if (mounted && g == generation) {
        setState(() {
          busy = false;
          error = 'לא ניתן לנגן. נסה שוב.';
        });
      }
    } finally {
      switching = false;
    }
  }

  int timestamp(dynamic value) {
    final s = '${value ?? ''}';
    final n = int.tryParse(s);

    if (n != null) {
      return n > 9999999999 ? n ~/ 1000 : n;
    }

    return (
      DateTime.tryParse(s)?.millisecondsSinceEpoch ?? 0
    ) ~/ 1000;
  }

  int startOf(dynamic x) =>
      timestamp(x['start_timestamp'] ?? x['start']);

  int endOf(dynamic x) =>
      timestamp(
        x['stop_timestamp'] ??
        x['end_timestamp'] ??
        x['end'] ??
        x['stop'],
      );

  int get now =>
      DateTime.now().millisecondsSinceEpoch ~/ 1000;

  dynamic get currentProgram {
    for (final x in programs) {
      if (startOf(x) <= now && endOf(x) > now) {
        return x;
      }
    }
    return null;
  }

  dynamic get nextProgram {
    for (final x in programs) {
      if (startOf(x) > now) return x;
    }
    return null;
  }

  Future<void> loadEpg(int g) async {
    final channelId = id;

    for (final action in [
      'get_short_epg',
      'get_simple_data_table',
    ]) {
      try {
        final d = await widget.api.get(action, {
          'stream_id': channelId,
          if (action == 'get_short_epg')
            'limit': '20',
        });

        final data = d is Map
            ? d['epg_listings']
            : d;

        if (data is! List || data.isEmpty) continue;

        final result = data.where((x) =>
            x is Map && endOf(x) > now).toList();

        result.sort(
          (a, b) => startOf(a).compareTo(startOf(b)),
        );

        if (!mounted || g != generation) return;

        if (result.isNotEmpty) {
          setState(() => programs = result);
          return;
        }
      } catch (_) {}
    }
  }

  Future<void> change(int next) async {
    if (busy ||
        switching ||
        changing ||
        next < 0 ||
        next >= widget.items.length ||
        next == index) return;

    changing = true;

    try {
      await save();

      if (!mounted) return;

      setState(() => index = next);

      await open();
    } finally {
      changing = false;
    }
  }

  void zap(int n) {
    if (!live || busy || switching) return;

    change(
      (index + n + widget.items.length) %
          widget.items.length,
    );
  }

  void seek(int seconds) {
    if (live || busy) return;

    final max = player.state.duration.inSeconds;

    if (max <= 0) return;

    final pos = (
      player.state.position.inSeconds + seconds
    ).clamp(0, max).toInt();

    player.seek(Duration(seconds: pos));
    showInfo();
  }

  void resize() {
    setState(() {
      fit = fit == BoxFit.contain
          ? BoxFit.cover
          : fit == BoxFit.cover
              ? BoxFit.fill
              : BoxFit.contain;
    });

    showInfo();
  }

  Future<void> toggleFullscreen() async {
    fullscreen = !fullscreen;

    if (fullscreen) {
      await SystemChrome.setEnabledSystemUIMode(
        SystemUiMode.immersiveSticky,
      );

      await SystemChrome.setPreferredOrientations([
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
    } else {
      await SystemChrome.setEnabledSystemUIMode(
        SystemUiMode.edgeToEdge,
      );

      await SystemChrome.setPreferredOrientations([]);
    }

    if (mounted) {
      setState(() {});
      showInfo();
    }
  }

  Future<void> channelList() async {
    timer?.cancel();

    final selected = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      builder: (c) => SizedBox(
        height: MediaQuery.of(c).size.height * 0.75,
        child: Column(
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                'רשימת ערוצים',
                style: TextStyle(fontSize: 22),
              ),
            ),
            Expanded(
              child: ListView.builder(
                itemCount: widget.items.length,
                itemBuilder: (c, i) => ListTile(
                  selected: i == index,
                  leading: Icon(
                    i == index
                        ? Icons.play_arrow
                        : Icons.live_tv,
                  ),
                  title: Text(
                    itemName(widget.items[i]),
                  ),
                  onTap: () => Navigator.pop(c, i),
                ),
              ),
            ),
          ],
        ),
      ),
    );

    if (!mounted) return;

    if (selected != null) {
      await change(selected);
    }

    showInfo();
  }

  Future<void> audioMenu() async {
    timer?.cancel();

    await showModalBottomSheet<void>(
      context: context,
      builder: (c) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            const ListTile(title: Text('בחירת שמע')),
            ListTile(
              title: const Text('אוטומטי'),
              onTap: () {
                player.setAudioTrack(AudioTrack.auto());
                Navigator.pop(c);
              },
            ),
            for (final track in player.state.tracks.audio)
              ListTile(
                title: Text(
                  track.title ??
                  track.language ??
                  track.id,
                ),
                onTap: () {
                  player.setAudioTrack(track);
                  Navigator.pop(c);
                },
              ),
          ],
        ),
      ),
    );

    showInfo();
  }

  Future<void> subtitleMenu() async {
    timer?.cancel();

    await showModalBottomSheet<void>(
      context: context,
      builder: (c) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            const ListTile(title: Text('כתוביות')),
            ListTile(
              title: const Text('ללא כתוביות'),
              onTap: () {
                player.setSubtitleTrack(
                  SubtitleTrack.no(),
                );
                Navigator.pop(c);
              },
            ),
            for (final track
                in player.state.tracks.subtitle)
              ListTile(
                title: Text(
                  track.title ??
                  track.language ??
                  track.id,
                ),
                onTap: () {
                  player.setSubtitleTrack(track);
                  Navigator.pop(c);
                },
              ),
          ],
        ),
      ),
    );

    showInfo();
  }

  String epgTime(int value) {
    final d = DateTime.fromMillisecondsSinceEpoch(
      value * 1000,
    );

    return '${d.hour.toString().padLeft(2, '0')}:'
        '${d.minute.toString().padLeft(2, '0')}';
  }

  Future<void> epgMenu() async {
    timer?.cancel();

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (c) => SizedBox(
        height: MediaQuery.of(c).size.height * 0.75,
        child: Column(
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                'לוח שידורים',
                style: TextStyle(fontSize: 22),
              ),
            ),
            Expanded(
              child: programs.isEmpty
                  ? const Center(
                      child: Text('אין נתוני EPG זמינים'),
                    )
                  : ListView.builder(
                      itemCount: programs.length,
                      itemBuilder: (c, i) {
                        final x = programs[i];

                        return ListTile(
                          selected: x == currentProgram,
                          title: Text(
                            decodeText(x['title']),
                          ),
                          subtitle: Text(
                            '${epgTime(startOf(x))} - '
                            '${epgTime(endOf(x))}\n'
                            '${decodeText(x['description'])}',
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );

    showInfo();
  }

  Widget epgInfo() {
    final current = currentProgram;
    final next = nextProgram;

    if (current == null) {
      return const Text(
        'אין מידע על התוכנית הנוכחית',
        style: TextStyle(color: Colors.white54),
      );
    }

    final start = startOf(current);
    final end = endOf(current);
    final total = end - start;

    final progress = total > 0
        ? ((now - start) / total)
            .clamp(0.0, 1.0).toDouble()
        : 0.0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          decodeText(current['title']),
          style: const TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 16,
          ),
        ),
        const SizedBox(height: 6),
        LinearProgressIndicator(
          value: progress,
          color: accent,
        ),
        Text(
          '${epgTime(start)} - ${epgTime(end)}'
          ' | נותרו ${(end - now + 59) ~/ 60} דקות',
        ),
        if (next != null)
          Text(
            'הבא: ${decodeText(next['title'])}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
      ],
    );
  }

  Widget vodControls() =>
      StreamBuilder<Duration>(
        stream: player.stream.position,
        builder: (c, s) {
          final pos =
              s.data ?? player.state.position;

          final total = player.state.duration;
          final max = total.inSeconds.toDouble();

          return Column(
            children: [
              Slider(
                value: max > 0
                    ? pos.inSeconds.toDouble()
                        .clamp(0.0, max).toDouble()
                    : 0,
                max: max > 0 ? max : 1,
                onChanged: max > 0 && !busy
                    ? (v) {
                        player.seek(
                          Duration(seconds: v.toInt()),
                        );
                        showInfo();
                      }
                    : null,
              ),
              Text(
                '${formatTime(pos)} / ${formatTime(total)}',
              ),
              Row(
                mainAxisAlignment:
                    MainAxisAlignment.center,
                children: [
                  IconButton(
                    onPressed: () => seek(-15),
                    icon: const Icon(Icons.replay_10),
                  ),
                  StreamBuilder<bool>(
                    stream: player.stream.playing,
                    builder: (_, s) => IconButton(
                      onPressed: busy
                          ? null
                          : () {
                              player.playOrPause();
                              showInfo();
                            },
                      iconSize: 36,
                      icon: Icon(
                        (s.data ?? player.state.playing)
                            ? Icons.pause_circle
                            : Icons.play_circle,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => seek(15),
                    icon: const Icon(Icons.forward_10),
                  ),
                  if (widget.type == 'series' &&
                      index < widget.items.length - 1)
                    IconButton(
                      tooltip: 'הפרק הבא',
                      onPressed: () => change(index + 1),
                      icon: const Icon(Icons.skip_next),
                    ),
                ],
              ),
            ],
          );
        },
      );

  @override
  void dispose() {
    generation++;

    timer?.cancel();
    saveTimer?.cancel();
    clock?.cancel();

    errors?.cancel();
    completed?.cancel();

    save();
    player.dispose();

    SystemChrome.setEnabledSystemUIMode(
      SystemUiMode.edgeToEdge,
    );

    SystemChrome.setPreferredOrientations([]);

    super.dispose();
  }

  @override
  Widget build(BuildContext c) => Scaffold(
    backgroundColor: Colors.black,
    body: Focus(
      autofocus: true,
      onKeyEvent: (_, e) {
        if (e is! KeyDownEvent) {
          return KeyEventResult.ignored;
        }

        final k = e.logicalKey;

        if (k == LogicalKeyboardKey.arrowRight ||
            k == LogicalKeyboardKey.arrowLeft) {
          final n =
              k == LogicalKeyboardKey.arrowRight
                  ? 1
                  : -1;

          if (live) {
            zap(n);
          } else {
            seek(n * 15);
          }

          showInfo();

          return KeyEventResult.handled;
        }

        if (k == LogicalKeyboardKey.enter ||
            k == LogicalKeyboardKey.select) {
          if (error.isNotEmpty) {
            open();
          } else if (!live && !busy) {
            player.playOrPause();
          }

          showInfo();

          return KeyEventResult.handled;
        }

        if (k == LogicalKeyboardKey.arrowUp ||
            k == LogicalKeyboardKey.arrowDown) {
          showInfo();
          return KeyEventResult.handled;
        }

        return KeyEventResult.ignored;
      },
      child: Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                if (overlay && !busy && error.isEmpty) {
                  setState(() => overlay = false);
                } else {
                  showInfo();
                }
              },
              onDoubleTap: resize,
              onHorizontalDragStart: (_) => swipe = 0,
              onHorizontalDragUpdate: (d) {
                swipe += d.delta.dx;
              },
              onHorizontalDragEnd: (_) {
                if (swipe.abs() < 50) return;

                final n = swipe > 0 ? 1 : -1;

                if (live) {
                  zap(n);
                } else {
                  seek(n * 15);
                }

                showInfo();
              },
              child: Video(
                controller: video,
                controls: NoVideoControls,
                fit: fit,
              ),
            ),
          ),
          if (busy)
            const Center(
              child: CircularProgressIndicator(
                color: accent,
              ),
            ),
          if (error.isNotEmpty)
            Center(
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(error),
                      FilledButton(
                        onPressed: open,
                        child: const Text('נסה שוב'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          if (overlay)
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: SafeArea(
                child: Container(
                  color: Colors.black54,
                  child: Row(
                    children: [
                      IconButton(
                        onPressed: () => Navigator.pop(c),
                        icon: const Icon(Icons.arrow_back),
                      ),
                      Expanded(
                        child: Text(
                          name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      IconButton(
                        tooltip: 'מסך מלא',
                        onPressed: toggleFullscreen,
                        icon: Icon(fullscreen
                            ? Icons.fullscreen_exit
                            : Icons.fullscreen),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          if (overlay)
            Positioned(
              bottom: 0,
              left: 0,
              right: 0,
              child: SafeArea(
                top: false,
                child: Container(
                  color: Colors.black87,
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (live) ...[
                        Row(
                          children: [
                            IconButton(
                              onPressed: () => zap(-1),
                              icon: const Icon(
                                Icons.chevron_left,
                              ),
                            ),
                            Expanded(
                              child: Text(
                                name,
                                textAlign: TextAlign.center,
                                maxLines: 1,
                                overflow:
                                    TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 20,
                                ),
                              ),
                            ),
                            IconButton(
                              onPressed: () => zap(1),
                              icon: const Icon(
                                Icons.chevron_right,
                              ),
                            ),
                          ],
                        ),
                        epgInfo(),
                      ] else
                        vodControls(),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          mainAxisAlignment:
                              MainAxisAlignment.center,
                          children: [
                            if (live)
                              IconButton(
                                tooltip: 'ערוצים',
                                onPressed: channelList,
                                icon: const Icon(
                                  Icons.list,
                                ),
                              ),
                            if (live)
                              IconButton(
                                tooltip: 'לוח שידורים',
                                onPressed: epgMenu,
                                icon: const Icon(
                                  Icons.calendar_month,
                                ),
                              ),
                            IconButton(
                              tooltip: 'שמע',
                              onPressed: audioMenu,
                              icon: const Icon(
                                Icons.audiotrack,
                              ),
                            ),
                            IconButton(
                              tooltip: 'כתוביות',
                              onPressed: subtitleMenu,
                              icon: const Icon(
                                Icons.subtitles,
                              ),
                            ),
                            IconButton(
                              tooltip: 'גודל תמונה',
                              onPressed: resize,
                              icon: const Icon(
                                Icons.aspect_ratio,
                              ),
                            ),
                            IconButton(
                              tooltip: 'חיבור מחדש',
                              onPressed: open,
                              icon: const Icon(
                                Icons.refresh,
                              ),
                            ),
                            if (widget.type == 'series')
                              IconButton(
                                tooltip: 'פרק הבא אוטומטי',
                                onPressed: () {
                                  setState(() =>
                                      autoNext = !autoNext);
                                  showInfo();
                                },
                                icon: Icon(
                                  Icons.playlist_play,
                                  color: autoNext
                                      ? accent
                                      : Colors.grey,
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
        ],
      ),
    ),
  );
}
