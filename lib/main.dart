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

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  MediaKit.ensureInitialized();
  runApp(MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: ThemeData.dark(useMaterial3: true),
    home: const Login(),
  ));
}

class Api {
  final String host, user, pass;
  Api(this.host, this.user, this.pass);

  Future<dynamic> get(String action,
      [Map<String, String> extra = const {}]) async {
    final uri = Uri.parse('$host/player_api.php').replace(
      queryParameters: {
        'username': user,
        'password': pass,
        if (action.isNotEmpty) 'action': action,
        ...extra
      },
    );
    final r = await http.get(uri)
        .timeout(const Duration(seconds: 30));
    if (r.statusCode != 200) {
      throw Exception('HTTP ${r.statusCode}');
    }
    return jsonDecode(r.body);
  }

  String url(String type, String id, String ext) =>
      '$host/$type/${Uri.encodeComponent(user)}/${Uri.encodeComponent(pass)}/$id.$ext';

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
        host.text = d['server'];
        user.text = d['username'];
        pass.text = d['password'];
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

      final a = Api(h, user.text.trim(), pass.text);
      final d = await a.get('');

      if (d['user_info']['auth'].toString() != '1') {
        throw Exception();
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
          MaterialPageRoute(builder: (_) => Home(a)),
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
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: busy
            ? const CircularProgressIndicator()
            : ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.all(24),
                children: [
                  const Icon(Icons.live_tv, size: 80),
                  const Text('IPTV IL',
                      style: TextStyle(fontSize: 36)),
                  TextField(
                    controller: host,
                    decoration: const InputDecoration(
                        labelText: 'Server URL'),
                  ),
                  TextField(
                    controller: user,
                    decoration: const InputDecoration(
                        labelText: 'Username'),
                  ),
                  TextField(
                    controller: pass,
                    obscureText: true,
                    decoration: const InputDecoration(
                        labelText: 'Password'),
                  ),
                  const SizedBox(height: 20),
                  ElevatedButton(
                    onPressed: login,
                    child: const Text('התחברות'),
                  ),
                  Text(error),
                ],
              ),
      ),
    ),
  );
}

class Home extends StatelessWidget {
  final Api api;
  const Home(this.api, {super.key});

  @override
  Widget build(BuildContext c) => Scaffold(
    appBar: AppBar(
      title: const Text('IPTV IL'),
      actions: [
        IconButton(
          icon: const Icon(Icons.logout),
          onPressed: () async {
            await storage.delete(key: 'account');
            if (c.mounted) {
              Navigator.pushReplacement(
                c,
                MaterialPageRoute(
                    builder: (_) => const Login()),
              );
            }
          },
        ),
      ],
    ),
    body: Center(
      child: Wrap(
        spacing: 20,
        runSpacing: 20,
        children: [
          for (final e in {
            'live': 'ערוצים חיים',
            'vod': 'סרטים',
            'series': 'סדרות'
          }.entries)
            SizedBox(
              width: 200,
              height: 120,
              child: ElevatedButton(
                onPressed: () => Navigator.push(
                  c,
                  MaterialPageRoute(
                    builder: (_) =>
                        Library(api, e.key, e.value),
                  ),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      e.key == 'live'
                          ? Icons.live_tv
                          : e.key == 'vod'
                              ? Icons.movie
                              : Icons.video_library,
                      size: 38,
                    ),
                    Text(e.value,
                        style: const TextStyle(fontSize: 24)),
                  ],
                ),
              ),
            ),
        ],
      ),
    ),
  );
}

class Library extends StatefulWidget {
  final Api api;
  final String type, title;

  const Library(this.api, this.type, this.title,
      {super.key});

  @override
  State<Library> createState() => _Library();
}

class _Library extends State<Library> {
  List cats = [], items = [];
  Set<String> hidden = {}, fav = {};
  String? selected;
  String query = '', error = '';
  bool busy = true, onlyFav = false;
  int generation = 0;

  String get key => '${widget.api.key}_${widget.type}';

  String id(dynamic x) =>
      (x['stream_id'] ?? x['series_id'] ?? x['id'])
          .toString();

  @override
  void initState() {
    super.initState();
    init();
  }

  Future<void> init() async {
    try {
      final p = await SharedPreferences.getInstance();
      hidden = (p.getStringList('hidden_$key') ?? [])
          .toSet();
      fav = (p.getStringList('fav_$key') ?? []).toSet();

      cats = List.from(await widget.api.get(
          'get_${widget.type}_categories'));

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

    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, update) => AlertDialog(
          title: const Text('בחירת קטגוריות'),
          content: SizedBox(
            width: 450,
            height: 350,
            child: ListView(
              children: [
                for (final x in cats)
                  CheckboxListTile(
                    title: Text('${x['category_name']}'),
                    value: !copy.contains(
                        '${x['category_id']}'),
                    onChanged: (v) => update(() {
                      if (v == true) {
                        copy.remove('${x['category_id']}');
                      } else {
                        copy.add('${x['category_id']}');
                      }
                    }),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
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
      selected = null;
    });

    await (await SharedPreferences.getInstance())
        .setStringList('hidden_$key', hidden.toList());

    await load();
  }

  Future<void> toggle(dynamic x) async {
    setState(() {
      if (!fav.add(id(x))) fav.remove(id(x));
    });

    await (await SharedPreferences.getInstance())
        .setStringList('fav_$key', fav.toList());
  }

  @override
  Widget build(BuildContext c) {
    final visible = items.where((x) =>
        !hidden.contains('${x['category_id']}') &&
        (!onlyFav || fav.contains(id(x))) &&
        '${x['name']}'.toLowerCase()
            .contains(query.toLowerCase())).toList();

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title),
        actions: [
          IconButton(
            onPressed: () =>
                setState(() => onlyFav = !onlyFav),
            icon: Icon(onlyFav
                ? Icons.favorite
                : Icons.favorite_border),
          ),
          IconButton(
            onPressed: manage,
            icon: const Icon(Icons.settings),
          ),
          IconButton(
            onPressed: load,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(8),
            child: TextField(
              onChanged: (s) => setState(() => query = s),
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: 'חיפוש',
              ),
            ),
          ),
          Expanded(
            child: Row(
              children: [
                SizedBox(
                  width: 170,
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
                              '${x['category_id']}')))
                        ListTile(
                          title: Text(
                              '${x['category_name']}'),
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
                          child: CircularProgressIndicator())
                      : error.isNotEmpty
                          ? Center(child: Text(error))
                          : ListView.builder(
                              itemCount: visible.length,
                              itemBuilder: (c, i) {
                                final x = visible[i];
                                final image =
                                    (x['stream_icon'] ??
                                     x['cover'] ?? '')
                                        .toString();

                                return ListTile(
                                  leading: image.startsWith('http')
                                      ? Image.network(
                                          image,
                                          width: 48,
                                          errorBuilder:
                                              (_, __, ___) =>
                                                  const Icon(Icons.tv),
                                        )
                                      : const Icon(
                                          Icons.play_circle),
                                  title: Text('${x['name']}'),
                                  trailing: IconButton(
                                    onPressed: () => toggle(x),
                                    icon: Icon(
                                      fav.contains(id(x))
                                          ? Icons.favorite
                                          : Icons.favorite_border,
                                    ),
                                  ),
                                  onTap: () => Navigator.push(
                                    c,
                                    MaterialPageRoute(
                                      builder: (_) =>
                                          widget.type == 'series'
                                              ? Episodes(widget.api, x)
                                              : Watch(widget.api,
                                                  widget.type, visible, i),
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
}

class Episodes extends StatelessWidget {
  final Api api;
  final dynamic item;

  const Episodes(this.api, this.item, {super.key});

  @override
  Widget build(BuildContext c) => Scaffold(
    appBar: AppBar(title: Text('${item['name']}')),
    body: FutureBuilder<dynamic>(
      future: api.get('get_series_info', {
        'series_id': '${item['series_id']}'
      }),
      builder: (c, s) {
        if (s.hasError) {
          return const Center(
              child: Text('טעינת פרקים נכשלה'));
        }
        if (!s.hasData) {
          return const Center(
              child: CircularProgressIndicator());
        }

        final e = s.data['episodes'];

        if (e is! Map) {
          return const Center(child: Text('אין פרקים'));
        }

        return ListView(
          children: [
            for (final season in e.entries)
              ExpansionTile(
                title: Text('עונה ${season.key}'),
                children: [
                  for (int i = 0;
                      i < (season.value as List).length;
                      i++)
                    ListTile(
                      title: Text(
                          '${season.value[i]['title']}'),
                      onTap: () => Navigator.push(
                        c,
                        MaterialPageRoute(
                          builder: (_) => Watch(
                            api,
                            'series',
                            List.from(season.value),
                            i,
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

  const Watch(this.api, this.type, this.items, this.start,
      {super.key});

  @override
  State<Watch> createState() => _Watch();
}

class _Watch extends State<Watch> {
  late final Player player;
  late final VideoController video;
  late int index;

  bool busy = true, overlay = true;
  String error = '', epg = '';

  Timer? timer, saveTimer;
  int generation = 0;
  StreamSubscription<String>? errors;

  dynamic get item => widget.items[index];

  String get id =>
      (item['stream_id'] ?? item['id']).toString();

  String get resumeKey =>
      'resume_${widget.api.key}_${widget.type}_$id';

  @override
  void initState() {
    super.initState();
    index = widget.start;
    player = Player();
    video = VideoController(player);

    errors = player.stream.error.listen((e) {
      if (mounted && !busy) {
        setState(() => error = 'שגיאת ניגון – נסה שוב');
      }
    });

    open();

    saveTimer = Timer.periodic(
        const Duration(seconds: 10), (_) => save());
  }

  Future<void> save() async {
    if (widget.type != 'live' && !busy) {
      final k = resumeKey;
      final pos = player.state.position.inSeconds;

      await (await SharedPreferences.getInstance())
          .setInt(k, pos);
    }
  }

  void showInfo() {
    if (!mounted) return;

    setState(() => overlay = true);
    timer?.cancel();

    timer = Timer(const Duration(seconds: 8), () {
      if (mounted) setState(() => overlay = false);
    });
  }

  Future<void> open() async {
    if (!mounted) return;
    final g = ++generation;

    setState(() {
      busy = true;
      error = '';
      epg = '';
    });

    showInfo();

    final live = widget.type == 'live';
    final type =
        widget.type == 'vod' ? 'movie' : widget.type;

    final urls = <String>[
      if ((item['direct_source'] ?? '')
          .toString().startsWith('http'))
        item['direct_source'].toString(),
      if (live) ...[
        widget.api.url(type, id, 'ts'),
        widget.api.url(type, id, 'm3u8'),
      ] else
        widget.api.url(
          type,
          id,
          (item['container_extension'] ?? 'mp4')
              .toString(),
        ),
    ];

    if (live) loadEpg(g);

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

        if (!live) {
          final pos =
              (await SharedPreferences.getInstance())
                  .getInt(resumeKey) ?? 0;

          if (pos > 0) {
            await player.seek(Duration(seconds: pos));
          }
        }

        if (mounted && g == generation) {
          setState(() => busy = false);
        }
        return;
      } catch (_) {}
    }

    if (mounted && g == generation) {
      setState(() {
        busy = false;
        error =
            'לא ניתן לנגן. בדוק תאימות שידור או מגבלת חיבורים.';
      });
    }
  }

  String decode(dynamic v) {
    final s = (v ?? '').toString();

    try {
      return utf8.decode(base64.decode(s));
    } catch (_) {
      return s;
    }
  }

  Future<void> loadEpg(int g) async {
    try {
      final d = await widget.api.get('get_short_epg', {
        'stream_id': id,
        'limit': '4',
      });

      final list = d['epg_listings'] as List;
      final now =
          DateTime.now().millisecondsSinceEpoch ~/ 1000;

      final current = list.where((x) =>
          (int.tryParse('${x['start_timestamp']}') ?? 0)
              <= now &&
          (int.tryParse('${x['stop_timestamp']}') ?? 0)
              > now).toList();

      if (current.isEmpty) return;

      final x = current.first;
      final end = int.parse('${x['stop_timestamp']}');
      final next = list.indexOf(x) + 1;

      if (mounted && g == generation) {
        setState(() {
          epg = '${decode(x['title'])} | '
              'נותרו ${(end - now + 59) ~/ 60} דקות'
              '${next < list.length ? ' | הבא: ${decode(list[next]['title'])}' : ''}';
        });
      }
    } catch (_) {}
  }

  void zap(int n) {
    if (busy || widget.type != 'live') return;

    index = (index + n + widget.items.length) %
        widget.items.length;

    open();
  }

  @override
  void dispose() {
    generation++;
    timer?.cancel();
    saveTimer?.cancel();
    errors?.cancel();
    save();
    player.dispose();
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
              k == LogicalKeyboardKey.arrowRight ? 1 : -1;

          if (widget.type == 'live') {
            zap(n);
          } else {
            final pos = player.state.position +
                Duration(seconds: n * 15);

            player.seek(
                pos.isNegative ? Duration.zero : pos);
          }

          showInfo();
          return KeyEventResult.handled;
        }

        if (k == LogicalKeyboardKey.enter ||
            k == LogicalKeyboardKey.select) {
          if (error.isNotEmpty) {
            open();
          } else if (widget.type != 'live') {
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
      child: GestureDetector(
        onTap: showInfo,
        child: Stack(
          children: [
            Positioned.fill(
              child: Video(
                controller: video,
                controls: NoVideoControls,
              ),
            ),
            if (busy)
              const Center(
                  child: CircularProgressIndicator()),
            if (error.isNotEmpty)
              Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(error),
                    ElevatedButton(
                      onPressed: open,
                      child: const Text('נסה שוב'),
                    ),
                  ],
                ),
              ),
            if (overlay)
              Positioned(
                bottom: 16,
                left: 16,
                right: 16,
                child: Container(
                  color: Colors.black87,
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          if (widget.type == 'live')
                            IconButton(
                              onPressed: () => zap(-1),
                              icon: const Icon(
                                  Icons.chevron_left),
                            ),
                          Expanded(
                            child: Text(
                              '${item['name'] ?? item['title'] ?? ''}',
                              style: const TextStyle(
                                  fontSize: 22),
                            ),
                          ),
                          if (widget.type == 'live')
                            IconButton(
                              onPressed: () => zap(1),
                              icon: const Icon(
                                  Icons.chevron_right),
                            ),
                          IconButton(
                            onPressed: () => Navigator.pop(c),
                            icon: const Icon(Icons.close),
                          ),
                        ],
                      ),
                      if (epg.isNotEmpty) Text(epg),
                      if (widget.type != 'live')
                        StreamBuilder<Duration>(
                          stream: player.stream.position,
                          builder: (_, s) {
                            final pos = s.data ?? Duration.zero;
                            final duration = player.state.duration;
                            return Column(
                              children: [
                                LinearProgressIndicator(
                                  value: duration.inSeconds > 0
                                      ? (pos.inSeconds /
                                          duration.inSeconds)
                                          .clamp(0.0, 1.0)
                                          .toDouble()
                                      : 0.0,
                                ),
                                Text(
                                  '${pos.toString().split(".").first} / '
                                  '${duration.toString().split(".").first}',
                                ),
                              ],
                            );
                          },
                        ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}
