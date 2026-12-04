import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

late Database db;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  db = await openDatabase(
    p.join(await getDatabasesPath(), 'weather.db'),
    version: 1,
    onCreate: (d, _) => d.execute(
        'CREATE TABLE city(name TEXT PRIMARY KEY, data TEXT, ts INTEGER)'),
  );
  runApp(MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: ThemeData(useMaterial3: true, colorSchemeSeed: Colors.blue),
    home: const Home(),
  ));
}

(String, String) wc(int c) => c == 0
    ? ('☀️', 'Saaf aasman')
    : c < 4
        ? ('⛅', 'Badal')
        : c < 50
            ? ('🌫️', 'Dhund')
            : c < 60
                ? ('🌦️', 'Halki phuhaar')
                : c < 70
                    ? ('🌧️', 'Baarish')
                    : c < 80
                        ? ('❄️', 'Barfbari')
                        : c < 90
                            ? ('🌧️', 'Tez baarish')
                            : ('⛈️', 'Aandhi / bijli');

class Home extends StatefulWidget {
  const Home({super.key});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  final ctl = TextEditingController();
  Map? w;
  String? msg;
  bool loading = false;
  List<String> history = [];

  @override
  void initState() {
    super.initState();
    _loadHistory().then((_) {
      if (history.isNotEmpty) search(history.first);
    });
  }

  Future<void> _loadHistory() async {
    final r = await db.query('city', orderBy: 'ts DESC');
    history = r.map((e) => e['name'] as String).toList();
  }

  Future<void> search(String q) async {
    q = q.trim();
    if (q.isEmpty) return;
    setState(() {
      loading = true;
      msg = null;
    });
    try {
      final g = jsonDecode((await http.get(Uri.https(
              'geocoding-api.open-meteo.com',
              '/v1/search',
              {'name': q, 'count': '1'})))
          .body);
      if (g['results'] == null) throw 'City nahi mili';
      final r = g['results'][0];
      final f = jsonDecode(
          (await http.get(Uri.https('api.open-meteo.com', '/v1/forecast', {
        'latitude': '${r['latitude']}',
        'longitude': '${r['longitude']}',
        'current':
            'temperature_2m,relative_humidity_2m,apparent_temperature,wind_speed_10m,weather_code',
        'daily': 'weather_code,temperature_2m_max,temperature_2m_min',
        'timezone': 'auto',
      })))
              .body);
      f['name'] = '${r['name']}, ${r['country'] ?? ''}';
      await db.insert(
          'city',
          {
            'name': f['name'],
            'data': jsonEncode(f),
            'ts': DateTime.now().millisecondsSinceEpoch
          },
          conflictAlgorithm: ConflictAlgorithm.replace);
      w = f;
    } catch (e) {
      final c = await db.query('city',
          where: 'name LIKE ?', whereArgs: ['$q%'], limit: 1);
      if (c.isNotEmpty) {
        w = jsonDecode(c.first['data'] as String);
        msg = 'Offline: purana saved data dikha raha hoon';
      } else {
        msg = e is String ? e : 'Internet check karein';
      }
    }
    await _loadHistory();
    setState(() => loading = false);
  }

  Widget _info(IconData i, String v, String l) => Expanded(
        child: Column(children: [
          Icon(i, color: Colors.white),
          Text(v, style: const TextStyle(color: Colors.white, fontSize: 16)),
          Text(l, style: const TextStyle(color: Colors.white70, fontSize: 12)),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final cur = w?['current'], d = w?['daily'];
    const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    const white = TextStyle(color: Colors.white);
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF2193B0), Color(0xFF6DD5ED)],
          ),
        ),
        child: SafeArea(
          child: ListView(padding: const EdgeInsets.all(16), children: [
            TextField(
              controller: ctl,
              textInputAction: TextInputAction.search,
              onSubmitted: search,
              decoration: InputDecoration(
                hintText: 'Shehar ka naam likhein',
                filled: true,
                fillColor: Colors.white,
                prefixIcon: const Icon(Icons.search),
                suffixIcon: IconButton(
                    icon: const Icon(Icons.arrow_forward),
                    onPressed: () => search(ctl.text)),
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(30),
                    borderSide: BorderSide.none),
              ),
            ),
            if (loading)
              const Padding(
                  padding: EdgeInsets.all(30),
                  child: Center(
                      child: CircularProgressIndicator(color: Colors.white))),
            if (msg != null)
              Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(msg!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.yellowAccent))),
            if (cur != null && !loading) ...[
              const SizedBox(height: 24),
              Text(w!['name'],
                  textAlign: TextAlign.center,
                  style: white.copyWith(fontSize: 22)),
              Text(wc(cur['weather_code']).$1,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 60)),
              Text('${cur['temperature_2m'].round()}°',
                  textAlign: TextAlign.center,
                  style: white.copyWith(fontSize: 64)),
              Text(wc(cur['weather_code']).$2,
                  textAlign: TextAlign.center,
                  style: white.copyWith(fontSize: 18)),
              const SizedBox(height: 20),
              Card(
                color: Colors.white24,
                elevation: 0,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  child: Row(children: [
                    _info(Icons.water_drop, '${cur['relative_humidity_2m']}%',
                        'Humidity'),
                    _info(Icons.air, '${cur['wind_speed_10m']} km/h', 'Wind'),
                    _info(
                        Icons.thermostat,
                        '${cur['apparent_temperature'].round()}°',
                        'Feels like'),
                  ]),
                ),
              ),
              Card(
                color: Colors.white24,
                elevation: 0,
                child: Column(children: [
                  for (var i = 0; i < 7; i++)
                    ListTile(
                      dense: true,
                      leading: Text(wc(d['weather_code'][i]).$1,
                          style: const TextStyle(fontSize: 22)),
                      title: Text(
                          days[DateTime.parse(d['time'][i]).weekday - 1],
                          style: white),
                      trailing: Text(
                          '${d['temperature_2m_max'][i].round()}° / ${d['temperature_2m_min'][i].round()}°',
                          style: white),
                    ),
                ]),
              ),
            ],
            if (history.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(spacing: 8, children: [
                for (final h in history)
                  InputChip(
                    label: Text(h.split(',').first),
                    onPressed: () => search(h.split(',').first),
                    onDeleted: () async {
                      await db
                          .delete('city', where: 'name = ?', whereArgs: [h]);
                      await _loadHistory();
                      setState(() {});
                    },
                  ),
              ]),
            ],
          ]),
        ),
      ),
    );
  }
}
