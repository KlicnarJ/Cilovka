import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'dart:math';
import 'package:fl_chart/fl_chart.dart';
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:screenshot/screenshot.dart';
import 'package:share_plus/share_plus.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:qr_flutter/qr_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import 'dart:typed_data'; // Přidáno pro práci s pamětí na webu

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AppSettings.init();
  runApp(const MetanaApp());
}

// ==========================================
// GLOBÁLNÍ FUNKCE PRO EXPORT (VERZE PRO WEB / PWA)
// ==========================================
Future<void> exportScreenshot(BuildContext context, ScreenshotController controller, String fileName, bool asPdf) async {
  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Připravuji soubor...')));
  try {
    final imageBytes = await controller.capture(delay: const Duration(milliseconds: 150));
    if (imageBytes == null) return;

    final String safeFileName = fileName.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '_');

    Uint8List finalBytes;
    String mimeType;
    String extension;

    if (asPdf) {
      final pdf = pw.Document();
      final pdfImage = pw.MemoryImage(imageBytes);

      pdf.addPage(pw.Page(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.all(20),
          build: (context) {
            return pw.Expanded(child: pw.Image(pdfImage, fit: pw.BoxFit.contain));
          }
      ));

      finalBytes = await pdf.save();
      mimeType = 'application/pdf';
      extension = '.pdf';
    } else {
      finalBytes = imageBytes;
      mimeType = 'image/png';
      extension = '.png';
    }

    // Vytvoření virtuálního souboru v paměti webového prohlížeče
    final xFile = XFile.fromData(finalBytes, mimeType: mimeType, name: '$safeFileName$extension');
    await Share.shareXFiles([xFile], text: 'Export: $fileName');

  } catch (e) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Chyba při exportu: $e')));
  }
}
// ==========================================
// GLOBÁLNÍ FUNKCE PRO NÁVOD K INSTALACI PWA
// ==========================================
void showInstallGuide(BuildContext context) {
  bool isDark = Theme.of(context).brightness == Brightness.dark;
  showModalBottomSheet(
      context: context,
      backgroundColor: isDark ? const Color(0xFF1E1822) : Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (context) {
        return Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.install_mobile, size: 48, color: Color(0xFF0084C9)),
              const SizedBox(height: 16),
              Text('Instalace na plochu', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: isDark ? Colors.white : Colors.black87)),
              const SizedBox(height: 16),
              Text('Chceš používat Cílovku jako plnohodnotnou aplikaci? Přidej si ji na plochu:', style: TextStyle(fontSize: 16, color: isDark ? Colors.grey : Colors.black87), textAlign: TextAlign.center),
              const SizedBox(height: 24),
              const ListTile(
                leading: Icon(Icons.apple, size: 32),
                title: Text('Pro iPhone (Safari)'),
                subtitle: Text('Klikni dole na ikonu Sdílení (čtvereček se šipkou) a vyber "Přidat na plochu".'),
              ),
              const ListTile(
                leading: Icon(Icons.android, size: 32),
                title: Text('Pro Android (Chrome)'),
                subtitle: Text('Klikni na tři tečky vpravo nahoře a vyber "Přidat na plochu".'),
              ),
              const SizedBox(height: 24),
              ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0084C9), minimumSize: const Size(double.infinity, 50)),
                onPressed: () => Navigator.pop(context),
                child: const Text('Rozumím', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
              )
            ],
          ),
        );
      }
  );
}

// ==========================================
// ZBYTEK APLIKACE (Identický s main.dart)
// ==========================================
class AppSettings {
  static late SharedPreferences prefs;
  static ValueNotifier<ThemeMode> themeNotifier = ValueNotifier(ThemeMode.dark);

  static Future<void> init() async {
    prefs = await SharedPreferences.getInstance();
    bool isDark = prefs.getBool('isDark') ?? true;
    themeNotifier.value = isDark ? ThemeMode.dark : ThemeMode.light;
    _loadHistory();
    globalHistoryNotifier.addListener(() {
      _saveHistory();
    });
  }

  static String get defaultName => prefs.getString('defaultName') ?? '';
  static Future<void> setDefaultName(String v) async => await prefs.setString('defaultName', v);
  static String get defaultSurface => prefs.getString('defaultSurface') ?? 'Asfalt';
  static Future<void> setDefaultSurface(String v) async => await prefs.setString('defaultSurface', v);

  static void toggleTheme(bool isDark) {
    themeNotifier.value = isDark ? ThemeMode.dark : ThemeMode.light;
    prefs.setBool('isDark', isDark);
  }

  static void _loadHistory() {
    String? data = prefs.getString('history');
    if (data != null) {
      List<dynamic> jsonList = jsonDecode(data);
      globalHistoryNotifier.value = jsonList.map((e) => MatchData.fromJson(e)).toList();
    }
  }

  static Future<void> _saveHistory() async {
    List<Map<String, dynamic>> jsonList = globalHistoryNotifier.value.map((e) => e.toJson()).toList();
    await prefs.setString('history', jsonEncode(jsonList));
  }

  static Future<void> clearAllData() async {
    globalHistoryNotifier.value = [];
    await prefs.remove('history');
  }
}

class MatchData {
  String name;
  String date;
  String surface;
  String notes;
  bool includeInStats;
  List<List<int?>> scores;

  MatchData({
    required this.name,
    required this.date,
    required this.surface,
    required this.notes,
    this.includeInStats = true,
  }) : scores = List.generate(8, (_) => List.filled(6, null));

  int get grandTotal {
    int total = 0;
    for (var discipline in scores) {
      for (var score in discipline) {
        if (score != null) total += score;
      }
    }
    return total;
  }

  int get round1Total => _sumRound(0, 4);
  int get round2Total => _sumRound(4, 8);

  int _sumRound(int start, int end) {
    int total = 0;
    for (int i = start; i < end; i++) {
      for (var score in scores[i]) {
        if (score != null) total += score;
      }
    }
    return total;
  }

  int getDisciplineTotal(List<int> indices) {
    int total = 0;
    for (int idx in indices) {
      for (var score in scores[idx]) {
        if (score != null) total += score;
      }
    }
    return total;
  }

  Map<String, dynamic> toJson() => {
    'name': name,
    'date': date,
    'surface': surface,
    'notes': notes,
    'includeInStats': includeInStats,
    'scores': scores,
  };

  factory MatchData.fromJson(Map<String, dynamic> json) {
    var m = MatchData(
      name: json['name'],
      date: json['date'],
      surface: json['surface'],
      notes: json['notes'],
      includeInStats: json['includeInStats'] ?? true,
    );
    List<dynamic> loadedScores = json['scores'];
    m.scores = loadedScores.map((disc) => (disc as List<dynamic>).map((e) => e as int?).toList()).toList();
    return m;
  }
}

ValueNotifier<List<MatchData>> globalHistoryNotifier = ValueNotifier([]);

class PieChartHelper {
  static Color getColorForScore(int score) {
    switch (score) {
      case 0: return Colors.white;
      case 2: return const Color(0xFFB3E5FC);
      case 4: return const Color(0xFF81D4FA);
      case 5: return const Color(0xFF4FC3F7);
      case 6: return const Color(0xFF29B6F6);
      case 8: return const Color(0xFF039BE5);
      case 10: return const Color(0xFF01579B);
      default: return Colors.grey;
    }
  }

  static Widget buildPieChartWidget(MatchData match, List<int> indices, bool isDark) {
    Map<int, int> scoreCounts = {0: 0, 2: 0, 4: 0, 5: 0, 6: 0, 8: 0, 10: 0};
    int totalThrows = 0;

    for (int idx in indices) {
      for (var score in match.scores[idx]) {
        if (score != null) {
          scoreCounts[score] = (scoreCounts[score] ?? 0) + 1;
          totalThrows++;
        }
      }
    }

    if (totalThrows == 0) {
      return const SizedBox(height: 200, child: Center(child: Text('Zatím nebyly zaznamenány žádné hody.')));
    }

    List<PieChartSectionData> pieSections = [];
    scoreCounts.forEach((score, count) {
      if (count > 0) {
        final double percentage = (count / totalThrows) * 100;
        pieSections.add(
            PieChartSectionData(
              color: getColorForScore(score),
              value: count.toDouble(),
              title: '${percentage.toStringAsFixed(0)}%',
              radius: 50,
              borderSide: BorderSide(color: isDark ? Colors.transparent : Colors.black12, width: 1),
              titleStyle: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: score == 0 || !isDark ? Colors.black : Colors.white),
            )
        );
      }
    });

    return SizedBox(
      height: 200,
      child: Row(
        children: [
          Expanded(
            flex: 2,
            child: PieChart(PieChartData(sections: pieSections, centerSpaceRadius: 35, sectionsSpace: 2)),
          ),
          Expanded(
            flex: 1,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: scoreCounts.keys.where((k) => scoreCounts[k]! > 0).map((score) {
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4.0),
                  child: Row(
                    children: [
                      Container(width: 12, height: 12, decoration: BoxDecoration(color: getColorForScore(score), shape: BoxShape.circle, border: Border.all(color: Colors.black26))),
                      const SizedBox(width: 8),
                      Text('$score bodů (${scoreCounts[score]}x)', style: TextStyle(fontSize: 12, color: isDark ? Colors.white : Colors.black87)),
                    ],
                  ),
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }
}

class MetanaApp extends StatelessWidget {
  const MetanaApp({super.key});
  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
        valueListenable: AppSettings.themeNotifier,
        builder: (context, currentTheme, child) {
          return MaterialApp(
            title: 'Cílovka',
            debugShowCheckedModeBanner: false,
            themeMode: currentTheme,
            theme: ThemeData(
              brightness: Brightness.light,
              scaffoldBackgroundColor: const Color(0xFFF5F7FA),
              appBarTheme: const AppBarTheme(backgroundColor: Color(0xFFF5F7FA), foregroundColor: Colors.black, elevation: 0),
              useMaterial3: true,
            ),
            darkTheme: ThemeData(
              brightness: Brightness.dark,
              scaffoldBackgroundColor: const Color(0xFF151016),
              appBarTheme: const AppBarTheme(backgroundColor: Color(0xFF151016), elevation: 0),
              useMaterial3: true,
            ),
            home: const MainScreen(),
          );
        }
    );
  }
}

class MainScreen extends StatefulWidget {
  const MainScreen({super.key});
  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> {
  int _currentIndex = 1;

  @override
  Widget build(BuildContext context) {
    bool isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            ClipRRect(borderRadius: BorderRadius.circular(4), child: Image.asset('assets/hrac.jpeg', height: 36, width: 36, fit: BoxFit.cover)),
            const SizedBox(width: 12),
            const Text('Cílovka', style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold)),
          ],
        ),
        actions: [
          // TOTO JE TVÉ NOVÉ TLAČÍTKO PRO INSTALACI
          IconButton(
              icon: const Icon(Icons.install_mobile, size: 28, color: Color(0xFF0084C9)),
              onPressed: () => showInstallGuide(context)
          ),
          IconButton(
              icon: const Icon(Icons.settings, size: 28),
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (context) => const SettingsScreen()))
          ),
          const SizedBox(width: 8),
        ],
        bottom: PreferredSize(preferredSize: const Size.fromHeight(2.0), child: Container(color: const Color(0xFF0084C9), height: 2.0)),
      ),
      body: ValueListenableBuilder<List<MatchData>>(
        valueListenable: globalHistoryNotifier,
        builder: (context, history, child) {
          return IndexedStack(
            index: _currentIndex,
            children: [
              StatisticsScreen(history: history, onGoToResults: () => setState(() => _currentIndex = 2)),
              Center(child: Text('Připraven na hru!\nKlikni na modré tlačítko dole.', textAlign: TextAlign.center, style: TextStyle(fontSize: 20, color: isDark ? Colors.white : Colors.black87))),
              ResultsListScreen(history: history),
            ],
          );
        },
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () {
          Navigator.push(context, MaterialPageRoute(builder: (context) => const SetupGameScreen()));
        },
        backgroundColor: const Color(0xFF0084C9),
        elevation: 4,
        shape: const CircleBorder(),
        child: const Icon(Icons.sports_score, size: 36, color: Colors.white),
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerDocked,
      bottomNavigationBar: BottomAppBar(
        color: isDark ? const Color(0xFF1E1822) : Colors.white,
        shape: const CircularNotchedRectangle(),
        notchMargin: 8.0,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            IconButton(icon: Icon(Icons.bar_chart, size: 32, color: _currentIndex == 0 ? const Color(0xFF0084C9) : Colors.grey), onPressed: () => setState(() => _currentIndex = 0)),
            const SizedBox(width: 40),
            IconButton(icon: Icon(Icons.format_list_numbered, size: 32, color: _currentIndex == 2 ? const Color(0xFF0084C9) : Colors.grey), onPressed: () => setState(() => _currentIndex = 2)),
          ],
        ),
      ),
    );
  }
}

class SinglePieChartScreen extends StatelessWidget {
  final MatchData match;
  final String title;
  final List<int> indices;

  SinglePieChartScreen({super.key, required this.match, required this.title, required this.indices});
  final ScreenshotController _sc = ScreenshotController();

  @override
  Widget build(BuildContext context) {
    bool isDark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      appBar: AppBar(
        title: Text('Rozložení: $title'),
        actions: [
          IconButton(icon: const Icon(Icons.picture_as_pdf), onPressed: () => exportScreenshot(context, _sc, 'graf_${match.name}', true)),
          IconButton(icon: const Icon(Icons.image), onPressed: () => exportScreenshot(context, _sc, 'graf_${match.name}', false)),
        ],
      ),
      body: Screenshot(
        controller: _sc,
        child: Container(
          color: isDark ? const Color(0xFF151016) : const Color(0xFFF5F7FA),
          padding: const EdgeInsets.all(16.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('${match.name} | ${match.date}', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: isDark ? Colors.white : Colors.black87)),
              const SizedBox(height: 8),
              Text('Celkem v disciplíně: ${match.getDisciplineTotal(indices)} bodů', style: const TextStyle(fontSize: 16, color: Color(0xFF0084C9), fontWeight: FontWeight.bold)),
              const SizedBox(height: 40),
              PieChartHelper.buildPieChartWidget(match, indices, isDark),
            ],
          ),
        ),
      ),
    );
  }
}

class MatchDrilldownScreen extends StatelessWidget {
  final MatchData match;
  MatchDrilldownScreen({super.key, required this.match});
  final ScreenshotController _sc = ScreenshotController();

  Widget _buildDisciplineTile(BuildContext context, String title, List<int> indices, bool isDark) {
    return Card(
      color: isDark ? const Color(0xFF344265) : Colors.white,
      margin: const EdgeInsets.symmetric(vertical: 8),
      elevation: isDark ? 1 : 3,
      child: InkWell(
        onTap: () {
          Navigator.push(context, MaterialPageRoute(builder: (_) => SinglePieChartScreen(match: match, title: title, indices: indices)));
        },
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(title, style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: isDark ? Colors.white : Colors.black87)),
              Row(
                children: [
                  Text('${match.getDisciplineTotal(indices)} b.', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Color(0xFF0084C9))),
                  const SizedBox(width: 8),
                  Icon(Icons.pie_chart, color: isDark ? Colors.white54 : Colors.black54),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    bool isDark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Výsledky disciplín'),
        actions: [
          IconButton(icon: const Icon(Icons.picture_as_pdf), onPressed: () => exportScreenshot(context, _sc, 'discipliny_${match.name}', true)),
          IconButton(icon: const Icon(Icons.image), onPressed: () => exportScreenshot(context, _sc, 'discipliny_${match.name}', false)),
        ],
      ),
      body: Screenshot(
        controller: _sc,
        child: Container(
          color: isDark ? const Color(0xFF151016) : const Color(0xFFF5F7FA),
          child: ListView(
            padding: const EdgeInsets.all(16.0),
            children: [
              Text('${match.name} | ${match.date}', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: isDark ? Colors.white : Colors.black87)),
              const SizedBox(height: 8),
              Text('Celkový výsledek zápasu: ${match.grandTotal} bodů', style: const TextStyle(fontSize: 16, color: Colors.grey)),
              const SizedBox(height: 24),
              const Text('Kliknutím na dlaždici otevřeš koláčový graf disciplíny:', style: TextStyle(fontSize: 14, color: Color(0xFF0084C9))),
              const SizedBox(height: 12),
              _buildDisciplineTile(context, 'Přední másla', [0, 4], isDark),
              _buildDisciplineTile(context, 'Střely', [1, 5], isDark),
              _buildDisciplineTile(context, 'Zadní másla', [2, 6], isDark),
              _buildDisciplineTile(context, 'Odrážení a přirážení', [3, 7], isDark),
            ],
          ),
        ),
      ),
    );
  }
}

class ComparePieChartsScreen extends StatelessWidget {
  final List<MatchData> matches;
  final String title;
  final List<int> indices;
  ComparePieChartsScreen({super.key, required this.matches, required this.title, required this.indices});
  final ScreenshotController _sc = ScreenshotController();

  @override
  Widget build(BuildContext context) {
    bool isDark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      appBar: AppBar(
        title: Text('Porovnání: $title'),
        actions: [
          IconButton(icon: const Icon(Icons.picture_as_pdf), onPressed: () => exportScreenshot(context, _sc, 'porovnani_grafu', true)),
          IconButton(icon: const Icon(Icons.image), onPressed: () => exportScreenshot(context, _sc, 'porovnani_grafu', false)),
        ],
      ),
      body: Screenshot(
        controller: _sc,
        child: Container(
          color: isDark ? const Color(0xFF151016) : const Color(0xFFF5F7FA),
          child: ListView.builder(
            padding: const EdgeInsets.all(16.0),
            itemCount: matches.length,
            itemBuilder: (context, index) {
              MatchData m = matches[index];
              return Card(
                color: isDark ? const Color(0xFF1E1822) : Colors.white,
                margin: const EdgeInsets.only(bottom: 24),
                child: Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Column(
                    children: [
                      Text('${m.name} (${m.date}) - ${m.getDisciplineTotal(indices)} b.', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: isDark ? Colors.white : Colors.black87)),
                      const SizedBox(height: 16),
                      PieChartHelper.buildPieChartWidget(m, indices, isDark),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class CompareMatchesScreen extends StatelessWidget {
  final List<MatchData> matches;
  CompareMatchesScreen({super.key, required this.matches});
  final ScreenshotController _sc = ScreenshotController();

  Widget _buildDisciplineComparisonRow(BuildContext context, String title, List<int> indices, bool isDark) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8.0),
          child: Text(title, style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: isDark ? Colors.white : Colors.black87)),
        ),
        InkWell(
          onTap: () {
            Navigator.push(context, MaterialPageRoute(builder: (_) => ComparePieChartsScreen(matches: matches, title: title, indices: indices)));
          },
          child: Row(
            children: matches.map((m) {
              int total = m.getDisciplineTotal(indices);
              return Expanded(
                child: Card(
                  color: isDark ? const Color(0xFF344265) : Colors.white,
                  elevation: isDark ? 1 : 3,
                  margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                  child: Padding(
                    padding: const EdgeInsets.all(12.0),
                    child: Column(
                      children: [
                        Text(m.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: isDark ? Colors.grey : Colors.black54)),
                        const SizedBox(height: 4),
                        Text('$total', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Color(0xFF0084C9))),
                      ],
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ),
        const SizedBox(height: 16),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    bool isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Porovnání zápasů'),
        actions: [
          IconButton(icon: const Icon(Icons.picture_as_pdf), onPressed: () => exportScreenshot(context, _sc, 'porovnani', true)),
          IconButton(icon: const Icon(Icons.image), onPressed: () => exportScreenshot(context, _sc, 'porovnani', false)),
        ],
      ),
      body: Screenshot(
        controller: _sc,
        child: Container(
          color: isDark ? const Color(0xFF151016) : const Color(0xFFF5F7FA),
          child: ListView(
            padding: const EdgeInsets.all(12.0),
            children: [
              const Text('Kliknutím na libovolný řádek zobrazíš porovnání koláčových grafů', style: TextStyle(color: Color(0xFF0084C9), fontStyle: FontStyle.italic), textAlign: TextAlign.center),
              const SizedBox(height: 16),
              _buildDisciplineComparisonRow(context, 'Celkový výsledek', [0,1,2,3,4,5,6,7], isDark),
              const Divider(),
              _buildDisciplineComparisonRow(context, 'Přední másla', [0, 4], isDark),
              _buildDisciplineComparisonRow(context, 'Střely', [1, 5], isDark),
              _buildDisciplineComparisonRow(context, 'Zadní másla', [2, 6], isDark),
              _buildDisciplineComparisonRow(context, 'Odrážení a přirážení', [3, 7], isDark),
            ],
          ),
        ),
      ),
    );
  }
}

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});
  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final TextEditingController _defNameController = TextEditingController(text: AppSettings.defaultName);
  String _defSurface = AppSettings.defaultSurface;

  @override
  Widget build(BuildContext context) {
    bool isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(title: const Text('Nastavení')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16.0, 16.0, 16.0, 40.0),
          children: [
            const Text('Výchozí hodnoty pro novou hru', style: TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF0084C9))),
            const SizedBox(height: 16),
            TextField(controller: _defNameController, decoration: const InputDecoration(labelText: 'Výchozí jméno', border: OutlineInputBorder()), onChanged: (val) => AppSettings.setDefaultName(val)),
            const SizedBox(height: 16),
            const Text('Výchozí povrch:'),
            Row(
              children: [
                Radio<String>(value: 'Asfalt', groupValue: _defSurface, onChanged: (val) {
                  setState(() => _defSurface = val!);
                  AppSettings.setDefaultSurface(val!);
                }, activeColor: const Color(0xFF0084C9)),
                const Text('Asfalt'),
                const SizedBox(width: 20),
                Radio<String>(value: 'Led', groupValue: _defSurface, onChanged: (val) {
                  setState(() => _defSurface = val!);
                  AppSettings.setDefaultSurface(val!);
                }, activeColor: const Color(0xFF0084C9)),
                const Text('Led'),
              ],
            ),
            const Divider(height: 40),

            const Text('O aplikaci', style: TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF0084C9))),
            const SizedBox(height: 16),
            Center(
              child: QrImageView(
                data: 'https://www.klicnar.cz/cilovka',
                version: QrVersions.auto,
                size: 200.0,
                backgroundColor: Colors.white,
              ),
            ),
            // Původní část kódu v nastavení:
            TextButton(
              onPressed: () async {
                final Uri url = Uri.parse('https://www.klicnar.cz/cilovka');
                if (!await launchUrl(url, mode: LaunchMode.externalApplication)) {
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Odkaz se nepodařilo otevřít.')));
                }
              },
              child: const Text('www.klicnar.cz/cilovka', style: TextStyle(color: Color(0xFF0084C9), decoration: TextDecoration.underline)),
            ),

            // TADY PŘIDÁŠ TENTO NOVÝ BLOK:
            const SizedBox(height: 16),
            ListTile(
              leading: const Icon(Icons.install_mobile, color: Color(0xFF0084C9), size: 32),
              title: const Text('Nainstalovat aplikaci na plochu', style: TextStyle(fontWeight: FontWeight.bold)),
              subtitle: const Text('Zobrazit návod k instalaci pro iOS i Android.'),
              onTap: () => showInstallGuide(context),
            ),
            // ZBYTEK PŮVODNÍHO KÓDU...
            const Divider(height: 40),
            const Divider(height: 40),

            const Text('Vzhled', style: TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF0084C9))),
            SwitchListTile(title: const Text('Tmavý režim'), activeColor: const Color(0xFF0084C9), value: isDark, onChanged: (val) => AppSettings.toggleTheme(val)),
            const Divider(height: 40),

            const Text('Správa dat', style: TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF0084C9))),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent.withOpacity(0.1), foregroundColor: Colors.redAccent, elevation: 0),
              icon: const Icon(Icons.delete_forever),
              label: const Text('Vymazat veškerá data a historii'),
              onPressed: () {
                showDialog(
                    context: context,
                    builder: (context) => AlertDialog(
                      title: const Text('Opravdu vymazat?'),
                      content: const Text('Tato akce nenávratně smaže všechny odehrané zápasy a statistiky.'),
                      actions: [
                        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Zrušit')),
                        TextButton(
                            onPressed: () {
                              AppSettings.clearAllData();
                              Navigator.pop(context);
                              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Všechna data byla smazána.')));
                            },
                            child: const Text('Smazat', style: TextStyle(color: Colors.redAccent, fontWeight: FontWeight.bold))
                        ),
                      ],
                    )
                );
              },
            )
          ],
        ),
      ),
    );
  }
}

class StatisticsScreen extends StatelessWidget {
  final List<MatchData> history;
  final VoidCallback onGoToResults;
  const StatisticsScreen({super.key, required this.history, required this.onGoToResults});

  @override
  Widget build(BuildContext context) {
    bool isDark = Theme.of(context).brightness == Brightness.dark;
    Color cardColor = isDark ? const Color(0xFF1E1822) : Colors.white;
    Color borderColor = isDark ? const Color(0xFF344265) : Colors.grey.withOpacity(0.3);
    Color textColor = isDark ? Colors.white : Colors.black87;

    List<MatchData> statsHistory = history.where((m) => m.includeInStats).toList();

    if (statsHistory.isEmpty) {
      return Center(child: Text('Nemáš žádné zápasy započítané do statistik.', textAlign: TextAlign.center, style: TextStyle(fontSize: 18, color: isDark ? Colors.grey : Colors.black54)));
    }

    int totalGames = statsHistory.length;
    MatchData bestMatch = statsHistory.reduce((curr, next) => curr.grandTotal > next.grandTotal ? curr : next);
    int maxScore = bestMatch.grandTotal;

    double avgTotal = statsHistory.map((m) => m.grandTotal).reduce((a, b) => a + b) / totalGames;
    var asfaltGames = statsHistory.where((m) => m.surface == 'Asfalt');
    double avgAsfalt = asfaltGames.isEmpty ? 0 : asfaltGames.map((m) => m.grandTotal).reduce((a, b) => a + b) / asfaltGames.length;
    var ledGames = statsHistory.where((m) => m.surface == 'Led');
    double avgLed = ledGames.isEmpty ? 0 : ledGames.map((m) => m.grandTotal).reduce((a, b) => a + b) / ledGames.length;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              _buildTopClickableCard('Odehráno', '$totalGames', Icons.sports_score, onGoToResults, cardColor, borderColor, textColor),
              const SizedBox(width: 16),
              _buildTopClickableCard('Maximum', '$maxScore', Icons.emoji_events, () {
                Navigator.push(context, MaterialPageRoute(builder: (context) => ResultSummaryScreen(match: bestMatch)));
              }, cardColor, borderColor, textColor),
            ],
          ),
          const SizedBox(height: 16),
          Material(
            color: cardColor,
            borderRadius: BorderRadius.circular(12),
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () {
                Navigator.push(context, MaterialPageRoute(builder: (context) => OverallStatsScreen(history: statsHistory)));
              },
              child: Container(
                height: 110,
                padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
                decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: borderColor, width: 1)),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    _buildSubAverage('Asfalt', avgAsfalt, textColor),
                    Container(width: 1, color: borderColor),
                    _buildMainAverage('Průměr', avgTotal, textColor),
                    Container(width: 1, color: borderColor),
                    _buildSubAverage('Led', avgLed, textColor),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 24),
          Text('Statistiky disciplín', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: isDark ? Colors.grey : Colors.black54)),
          const SizedBox(height: 12),

          _buildDisciplineCard(context, 'Přední másla', Icons.looks_one, [0, 4], statsHistory, cardColor, borderColor, textColor),
          const SizedBox(height: 8),
          _buildDisciplineCard(context, 'Střely', Icons.my_location, [1, 5], statsHistory, cardColor, borderColor, textColor),
          const SizedBox(height: 8),
          _buildDisciplineCard(context, 'Zadní másla', Icons.looks_two, [2, 6], statsHistory, cardColor, borderColor, textColor),
          const SizedBox(height: 8),
          _buildDisciplineCard(context, 'Odrážení a přirážení', Icons.compare_arrows, [3, 7], statsHistory, cardColor, borderColor, textColor),
          const SizedBox(height: 30),
        ],
      ),
    );
  }

  Widget _buildTopClickableCard(String title, String value, IconData icon, VoidCallback onTap, Color cardColor, Color borderColor, Color textColor) {
    return Expanded(
      child: Material(
        color: cardColor,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Container(
            height: 110,
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: borderColor, width: 1)),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 28, color: const Color(0xFF0084C9)),
                const SizedBox(height: 8),
                Text(title, style: const TextStyle(fontSize: 14, color: Colors.grey)),
                const SizedBox(height: 2),
                Text(value, style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold, color: textColor)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSubAverage(String label, double value, Color textColor) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(label, style: const TextStyle(fontSize: 12, color: Colors.grey)),
        const SizedBox(height: 4),
        Text(value == 0 ? '-' : value.toStringAsFixed(1), style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: textColor.withOpacity(0.8))),
      ],
    );
  }

  Widget _buildMainAverage(String label, double value, Color textColor) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(label, style: TextStyle(fontSize: 14, color: Color(0xFF0084C9), fontWeight: FontWeight.bold)),
        const SizedBox(height: 4),
        Text(value.toStringAsFixed(1), style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold, color: textColor)),
      ],
    );
  }

  Widget _buildDisciplineCard(BuildContext context, String title, IconData icon, List<int> indices, List<MatchData> statsHistory, Color cardColor, Color borderColor, Color textColor) {
    return Material(
      color: cardColor,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        onTap: () {
          Navigator.push(context, MaterialPageRoute(builder: (context) => DisciplineStatScreen(title: title, indices: indices, history: statsHistory)));
        },
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(8), border: Border.all(color: borderColor, width: 1)),
          child: Row(
            children: [
              Icon(icon, color: const Color(0xFF0084C9), size: 24),
              const SizedBox(width: 16),
              Text(title, style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: textColor)),
              const Spacer(),
              const Icon(Icons.chevron_right, color: Colors.grey),
            ],
          ),
        ),
      ),
    );
  }
}

class OverallStatsScreen extends StatefulWidget {
  final List<MatchData> history;
  const OverallStatsScreen({super.key, required this.history});

  @override
  State<OverallStatsScreen> createState() => _OverallStatsScreenState();
}

class _OverallStatsScreenState extends State<OverallStatsScreen> {
  String _selectedFilter = 'Oboje';
  final ScreenshotController _screenshotController = ScreenshotController();

  @override
  Widget build(BuildContext context) {
    bool isDark = Theme.of(context).brightness == Brightness.dark;

    List<MatchData> filteredMatches = widget.history;
    if (_selectedFilter == 'Asfalt') {
      filteredMatches = widget.history.where((m) => m.surface == 'Asfalt').toList();
    } else if (_selectedFilter == 'Led') {
      filteredMatches = widget.history.where((m) => m.surface == 'Led').toList();
    }

    double maxScore = filteredMatches.isEmpty ? 100.0 : filteredMatches.map((e) => e.grandTotal).reduce(max).toDouble();
    double maxYValue = ((maxScore / 20).ceil() * 20) + 20.0;

    List<BarChartGroupData> barGroups = [];
    for (int i = 0; i < filteredMatches.length; i++) {
      int matchTotal = filteredMatches[i].grandTotal;
      Color barColor = filteredMatches[i].surface == 'Asfalt' ? const Color(0xFF344265) : const Color(0xFF0084C9);

      barGroups.add(
          BarChartGroupData(
            x: i,
            showingTooltipIndicators: [0],
            barRods: [
              BarChartRodData(
                toY: matchTotal.toDouble(),
                color: barColor,
                width: filteredMatches.length > 15 ? 8 : 16,
                borderRadius: BorderRadius.circular(4),
              )
            ],
          )
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Celkový přehled'),
        actions: [
          IconButton(icon: const Icon(Icons.picture_as_pdf), onPressed: () => exportScreenshot(context, _screenshotController, 'celkove_statistiky', true)),
          IconButton(icon: const Icon(Icons.image), onPressed: () => exportScreenshot(context, _screenshotController, 'celkove_statistiky', false)),
        ],
      ),
      body: Screenshot(
        controller: _screenshotController,
        child: Container(
          color: isDark ? const Color(0xFF151016) : const Color(0xFFF5F7FA),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: SegmentedButton<String>(
                    segments: const [
                      ButtonSegment(value: 'Oboje', label: Text('Oboje')),
                      ButtonSegment(value: 'Asfalt', label: Text('Asfalt')),
                      ButtonSegment(value: 'Led', label: Text('Led')),
                    ],
                    selected: {_selectedFilter},
                    onSelectionChanged: (Set<String> newSelection) => setState(() => _selectedFilter = newSelection.first),
                    style: SegmentedButton.styleFrom(selectedBackgroundColor: const Color(0xFF0084C9), selectedForegroundColor: Colors.white),
                  ),
                ),
                const SizedBox(height: 24),
                Text('Úspěšnost v zápasech (Klikni pro detail)', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: isDark ? Colors.grey : Colors.black54)),
                const SizedBox(height: 24),
                if (barGroups.isEmpty)
                  const SizedBox(height: 200, child: Center(child: Text('Pro tento povrch nejsou žádná data.')))
                else
                  SizedBox(
                    height: 260,
                    child: BarChart(
                      BarChartData(
                        maxY: maxYValue,
                        barGroups: barGroups,
                        barTouchData: BarTouchData(
                          enabled: true,
                          touchTooltipData: BarTouchTooltipData(
                            tooltipPadding: EdgeInsets.zero,
                            tooltipMargin: 4,
                            getTooltipColor: (group) => Colors.transparent,
                            getTooltipItem: (group, groupIndex, rod, rodIndex) {
                              return BarTooltipItem(
                                rod.toY.round().toString(),
                                TextStyle(color: isDark ? Colors.white : Colors.black, fontWeight: FontWeight.bold, fontSize: 10),
                              );
                            },
                          ),
                          touchCallback: (FlTouchEvent event, barTouchResponse) {
                            if (event is FlTapUpEvent && barTouchResponse != null && barTouchResponse.spot != null) {
                              int index = barTouchResponse.spot!.touchedBarGroupIndex;
                              Navigator.push(context, MaterialPageRoute(builder: (_) => MatchDrilldownScreen(match: filteredMatches[index])));
                            }
                          },
                        ),
                        titlesData: FlTitlesData(
                          show: true,
                          topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                          rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                          bottomTitles: AxisTitles(
                            sideTitles: SideTitles(
                              showTitles: true,
                              reservedSize: 42,
                              getTitlesWidget: (value, meta) {
                                int index = value.toInt();
                                if (index < 0 || index >= filteredMatches.length) return const SizedBox();
                                try {
                                  List<String> parts = filteredMatches[index].date.split('.');
                                  return Padding(
                                    padding: const EdgeInsets.only(top: 6.0),
                                    child: Text('${parts[0]}.${parts[1]}\n${parts[2]}', textAlign: TextAlign.center, style: TextStyle(fontSize: 10, color: isDark ? Colors.grey : Colors.black87)),
                                  );
                                } catch (e) {
                                  return const SizedBox();
                                }
                              },
                            ),
                          ),
                          leftTitles: AxisTitles(
                            sideTitles: SideTitles(
                              showTitles: true,
                              reservedSize: 36,
                              interval: 20,
                              getTitlesWidget: (value, meta) => Text(value.toInt().toString(), style: TextStyle(fontSize: 10, color: isDark ? Colors.grey : Colors.black87)),
                            ),
                          ),
                        ),
                        borderData: FlBorderData(show: false),
                        gridData: FlGridData(
                          show: true,
                          drawVerticalLine: false,
                          getDrawingHorizontalLine: (value) => FlLine(color: isDark ? Colors.white12 : Colors.black12, strokeWidth: 1),
                        ),
                      ),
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

class DisciplineStatScreen extends StatefulWidget {
  final String title;
  final List<int> indices;
  final List<MatchData> history;

  const DisciplineStatScreen({super.key, required this.title, required this.indices, required this.history});

  @override
  State<DisciplineStatScreen> createState() => _DisciplineStatScreenState();
}

class _DisciplineStatScreenState extends State<DisciplineStatScreen> {
  String _selectedFilter = 'Oboje';
  final ScreenshotController _screenshotController = ScreenshotController();

  double _calcAvg(String surfaceType) {
    var filtered = widget.history.where((m) => m.surface == surfaceType).toList();
    if (filtered.isEmpty) return 0.0;
    int totalScore = 0;
    for (var match in filtered) {
      for (int idx in widget.indices) {
        for (var score in match.scores[idx]) {
          if (score != null) totalScore += score;
        }
      }
    }
    return totalScore / filtered.length;
  }

  @override
  Widget build(BuildContext context) {
    bool isDark = Theme.of(context).brightness == Brightness.dark;
    Color cardColor = isDark ? const Color(0xFF1E1822) : Colors.white;
    Color textColor = isDark ? Colors.white : Colors.black87;

    double avgAsfalt = _calcAvg('Asfalt');
    double avgLed = _calcAvg('Led');

    List<MatchData> filteredMatches = widget.history;
    if (_selectedFilter == 'Asfalt') {
      filteredMatches = widget.history.where((m) => m.surface == 'Asfalt').toList();
    } else if (_selectedFilter == 'Led') {
      filteredMatches = widget.history.where((m) => m.surface == 'Led').toList();
    }

    List<BarChartGroupData> barGroups = [];
    for (int i = 0; i < filteredMatches.length; i++) {
      int matchTotal = 0;
      for (int idx in widget.indices) {
        for (var score in filteredMatches[i].scores[idx]) {
          if (score != null) matchTotal += score;
        }
      }
      Color barColor = filteredMatches[i].surface == 'Asfalt' ? const Color(0xFF344265) : const Color(0xFF0084C9);

      barGroups.add(
          BarChartGroupData(
            x: i,
            showingTooltipIndicators: [0],
            barRods: [
              BarChartRodData(
                toY: matchTotal.toDouble(),
                color: barColor,
                width: filteredMatches.length > 15 ? 8 : 16,
                borderRadius: BorderRadius.circular(4),
              )
            ],
          )
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title),
        actions: [
          IconButton(icon: const Icon(Icons.picture_as_pdf), onPressed: () => exportScreenshot(context, _screenshotController, widget.title, true)),
          IconButton(icon: const Icon(Icons.image), onPressed: () => exportScreenshot(context, _screenshotController, widget.title, false)),
        ],
      ),
      body: Screenshot(
        controller: _screenshotController,
        child: Container(
          color: isDark ? const Color(0xFF151016) : const Color(0xFFF5F7FA),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    _buildStatBox('Průměr Asfalt', avgAsfalt, const Color(0xFF344265), cardColor, textColor),
                    const SizedBox(width: 16),
                    _buildStatBox('Průměr Led', avgLed, const Color(0xFF0084C9), cardColor, textColor),
                  ],
                ),
                const SizedBox(height: 24),
                Center(
                  child: SegmentedButton<String>(
                    segments: const [
                      ButtonSegment(value: 'Oboje', label: Text('Oboje')),
                      ButtonSegment(value: 'Asfalt', label: Text('Asfalt')),
                      ButtonSegment(value: 'Led', label: Text('Led')),
                    ],
                    selected: {_selectedFilter},
                    onSelectionChanged: (Set<String> newSelection) => setState(() => _selectedFilter = newSelection.first),
                    style: SegmentedButton.styleFrom(selectedBackgroundColor: const Color(0xFF0084C9), selectedForegroundColor: Colors.white),
                  ),
                ),
                const SizedBox(height: 24),

                Text('Úspěšnost zápasů (Klikni na sloupeček)', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: isDark ? Colors.grey : Colors.black54)),
                const SizedBox(height: 24),
                if (barGroups.isEmpty)
                  const SizedBox(height: 200, child: Center(child: Text('Pro tento povrch nejsou žádná data.')))
                else
                  SizedBox(
                    height: 240,
                    child: BarChart(
                      BarChartData(
                        maxY: 120,
                        barGroups: barGroups,
                        barTouchData: BarTouchData(
                          enabled: true,
                          touchTooltipData: BarTouchTooltipData(
                            tooltipPadding: EdgeInsets.zero,
                            tooltipMargin: 4,
                            getTooltipColor: (group) => Colors.transparent,
                            getTooltipItem: (group, groupIndex, rod, rodIndex) {
                              return BarTooltipItem(
                                rod.toY.round().toString(),
                                TextStyle(color: isDark ? Colors.white : Colors.black, fontWeight: FontWeight.bold, fontSize: 10),
                              );
                            },
                          ),
                          touchCallback: (FlTouchEvent event, barTouchResponse) {
                            if (event is FlTapUpEvent && barTouchResponse != null && barTouchResponse.spot != null) {
                              int index = barTouchResponse.spot!.touchedBarGroupIndex;
                              Navigator.push(context, MaterialPageRoute(builder: (_) => SinglePieChartScreen(match: filteredMatches[index], title: widget.title, indices: widget.indices)));
                            }
                          },
                        ),
                        titlesData: FlTitlesData(
                          show: true,
                          topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                          rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                          bottomTitles: AxisTitles(
                            sideTitles: SideTitles(
                              showTitles: true,
                              reservedSize: 42,
                              getTitlesWidget: (value, meta) {
                                int index = value.toInt();
                                if (index < 0 || index >= filteredMatches.length) return const SizedBox();
                                try {
                                  List<String> parts = filteredMatches[index].date.split('.');
                                  return Padding(
                                    padding: const EdgeInsets.only(top: 6.0),
                                    child: Text('${parts[0]}.${parts[1]}\n${parts[2]}', textAlign: TextAlign.center, style: TextStyle(fontSize: 10, color: isDark ? Colors.grey : Colors.black87)),
                                  );
                                } catch (e) {
                                  return const SizedBox();
                                }
                              },
                            ),
                          ),
                          leftTitles: AxisTitles(
                            sideTitles: SideTitles(
                              showTitles: true,
                              reservedSize: 30,
                              interval: 20,
                              getTitlesWidget: (value, meta) => Text(value.toInt().toString(), style: TextStyle(fontSize: 10, color: isDark ? Colors.grey : Colors.black87)),
                            ),
                          ),
                        ),
                        borderData: FlBorderData(show: false),
                        gridData: FlGridData(
                          show: true,
                          drawVerticalLine: false,
                          getDrawingHorizontalLine: (value) => FlLine(color: isDark ? Colors.white12 : Colors.black12, strokeWidth: 1),
                        ),
                      ),
                    ),
                  ),

                const SizedBox(height: 32),

                Text('Celkové rozložení hodů', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: isDark ? Colors.grey : Colors.black54)),
                const SizedBox(height: 16),

                PieChartHelper.buildPieChartWidget(
                    MatchData(name: '', date: '', surface: '', notes: '')..scores = List.generate(8, (i) {
                      List<int?> combinedScores = [];
                      for (var m in filteredMatches) { combinedScores.addAll(m.scores[i]); }
                      return combinedScores;
                    }),
                    widget.indices,
                    isDark
                ),

                const SizedBox(height: 20),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStatBox(String label, double value, Color borderColor, Color cardColor, Color textColor) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: cardColor,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: borderColor, width: 1),
        ),
        child: Column(
          children: [
            Text(label, style: const TextStyle(fontSize: 14, color: Colors.grey)),
            const SizedBox(height: 8),
            Text(value == 0 ? '-' : value.toStringAsFixed(1), style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold, color: textColor)),
          ],
        ),
      ),
    );
  }
}

class SetupGameScreen extends StatefulWidget {
  const SetupGameScreen({super.key});
  @override
  State<SetupGameScreen> createState() => _SetupGameScreenState();
}

class _SetupGameScreenState extends State<SetupGameScreen> {
  late TextEditingController _nameController;
  late TextEditingController _dateController;
  final TextEditingController _notesController = TextEditingController();
  late String _surface;
  bool _includeInStats = true;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: AppSettings.defaultName);
    _surface = AppSettings.defaultSurface;
    _dateController = TextEditingController(text: DateFormat('dd.MM.yyyy').format(DateTime.now()));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Nová hra')),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: ListView(
          children: [
            TextField(controller: _nameController, decoration: const InputDecoration(labelText: 'Jméno hráče', border: OutlineInputBorder())),
            const SizedBox(height: 16),
            TextField(controller: _dateController, decoration: const InputDecoration(labelText: 'Datum', border: OutlineInputBorder())),
            const SizedBox(height: 16),
            const Text('Povrch:', style: TextStyle(fontSize: 16)),
            Row(
              children: [
                Radio<String>(value: 'Asfalt', groupValue: _surface, onChanged: (val) => setState(() => _surface = val!), activeColor: const Color(0xFF0084C9)),
                const Text('Asfalt'),
                const SizedBox(width: 20),
                Radio<String>(value: 'Led', groupValue: _surface, onChanged: (val) => setState(() => _surface = val!), activeColor: const Color(0xFF0084C9)),
                const Text('Led'),
              ],
            ),
            const SizedBox(height: 8),
            SwitchListTile(title: const Text('Započítat hru do statistik'), activeColor: const Color(0xFF0084C9), contentPadding: EdgeInsets.zero, value: _includeInStats, onChanged: (bool value) => setState(() => _includeInStats = value)),
            const SizedBox(height: 8),
            TextField(controller: _notesController, maxLines: 3, decoration: const InputDecoration(labelText: 'Dodatečné info', border: OutlineInputBorder())),
            const SizedBox(height: 32),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0084C9), padding: const EdgeInsets.symmetric(vertical: 16)),
              onPressed: () {
                if (_nameController.text.trim().isEmpty) {
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Zadej jméno hráče!')));
                  return;
                }
                FocusScope.of(context).unfocus();

                MatchData newMatch = MatchData(
                  name: _nameController.text,
                  date: _dateController.text,
                  surface: _surface,
                  notes: _notesController.text,
                  includeInStats: _includeInStats,
                );
                Navigator.pushReplacement(context, MaterialPageRoute(builder: (context) => ScoreScreen(match: newMatch)));
              },
              child: const Text('Začít hrát', style: TextStyle(fontSize: 18, color: Colors.white)),
            ),
          ],
        ),
      ),
    );
  }
}

class ScoreScreen extends StatefulWidget {
  final MatchData match;
  const ScoreScreen({super.key, required this.match});
  @override
  State<ScoreScreen> createState() => _ScoreScreenState();
}

class _ScoreScreenState extends State<ScoreScreen> {
  final List<String> disciplines = [
    "1. Přední másla", "1. Střely", "1. Zadní másla", "1. Odrážení a přirážení",
    "2. Přední másla", "2. Střely", "2. Zadní másla", "2. Odrážení a přirážení"
  ];
  int currentDiscIndex = 0;

  List<int> _getPointsForDiscipline(String discName) {
    if (discName.contains("Střely")) return [0, 2, 5, 10];
    return [0, 2, 4, 6, 8, 10];
  }

  void _saveAndFinish() {
    if (!globalHistoryNotifier.value.contains(widget.match)) {
      globalHistoryNotifier.value = List.from(globalHistoryNotifier.value)..add(widget.match);
    }
    Navigator.pushReplacement(context, MaterialPageRoute(builder: (context) => ResultSummaryScreen(match: widget.match)));
  }

  void _onScoreSelected(int shotIndex, int score) {
    setState(() => widget.match.scores[currentDiscIndex][shotIndex] = score);
    if (!widget.match.scores[currentDiscIndex].contains(null)) {
      Future.delayed(const Duration(milliseconds: 400), () {
        if (mounted) {
          if (currentDiscIndex < disciplines.length - 1) setState(() => currentDiscIndex++);
          else _saveAndFinish();
        }
      });
    }
  }

  int _calculateLocalTotal() {
    int total = 0;
    for (int? s in widget.match.scores[currentDiscIndex]) {
      if (s != null) total += s;
    }
    return total;
  }

  Widget _buildScoreButton(int shotIndex, int score, bool isSelected, bool isDark) {
    return Expanded(
      child: GestureDetector(
        onTap: () => _onScoreSelected(shotIndex, score),
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 3.0),
          height: 50,
          decoration: BoxDecoration(
              color: isSelected ? (isDark ? const Color(0xFF0F1420) : Colors.white) : (isDark ? const Color(0xFF344265) : Colors.grey.shade300),
              borderRadius: BorderRadius.circular(6),
              border: isSelected ? Border.all(color: const Color(0xFF0084C9), width: 2) : null
          ),
          child: Center(child: Text(score.toString(), style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: isSelected ? const Color(0xFF0084C9) : (isDark ? Colors.white : Colors.black87)))),
        ),
      ),
    );
  }

  Widget _buildScoreRow(int shotIndex, List<int> availablePoints, bool isDark) {
    int? currentScore = widget.match.scores[currentDiscIndex][shotIndex];
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6.0, horizontal: 16.0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(flex: 5, child: Row(children: availablePoints.map((p) => _buildScoreButton(shotIndex, p, currentScore == p, isDark)).toList())),
          const SizedBox(width: 20),
          SizedBox(width: 40, child: Text((currentScore ?? 0).toString(), textAlign: TextAlign.right, style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: currentScore != null ? const Color(0xFF0084C9) : (isDark ? Colors.white : Colors.black87)))),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    bool isDark = Theme.of(context).brightness == Brightness.dark;
    String currentDiscName = disciplines[currentDiscIndex];
    List<int> availablePoints = _getPointsForDiscipline(currentDiscName);

    return Scaffold(
      appBar: AppBar(title: Text(currentDiscName, style: const TextStyle(fontWeight: FontWeight.bold)), leading: IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.pop(context))),
      body: SafeArea(
        child: Column(
          children: [
            const SizedBox(height: 10),
            for (int i = 0; i < 6; i++) _buildScoreRow(i, availablePoints, isDark),
            Padding(
              padding: const EdgeInsets.only(right: 16.0, top: 8.0),
              child: Align(alignment: Alignment.centerRight, child: Text('${_calculateLocalTotal()}', style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Color(0xFF0084C9)))),
            ),
            const Spacer(),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 12.0),
              color: isDark ? const Color(0xFF1E1822) : Colors.white,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  IconButton(icon: const Icon(Icons.arrow_back_ios, size: 28), color: currentDiscIndex > 0 ? (isDark ? Colors.white : Colors.black87) : Colors.transparent, onPressed: currentDiscIndex > 0 ? () => setState(() => currentDiscIndex--) : null),
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text('Celkem', style: TextStyle(color: Colors.grey, fontSize: 14)),
                      Text('${widget.match.grandTotal}', style: TextStyle(fontSize: 32, fontWeight: FontWeight.bold, color: isDark ? Colors.white : Colors.black87)),
                    ],
                  ),
                  currentDiscIndex < 7
                      ? IconButton(icon: const Icon(Icons.arrow_forward_ios, size: 28), color: isDark ? Colors.white : Colors.black87, onPressed: () => setState(() => currentDiscIndex++))
                      : ElevatedButton(
                    style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0084C9), padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8))),
                    onPressed: _saveAndFinish,
                    child: const Text('Konec', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white)),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class ResultSummaryScreen extends StatefulWidget {
  final MatchData match;
  const ResultSummaryScreen({super.key, required this.match});
  @override
  State<ResultSummaryScreen> createState() => _ResultSummaryScreenState();
}

class _ResultSummaryScreenState extends State<ResultSummaryScreen> {
  final ScreenshotController _screenshotController = ScreenshotController();

  void _showEditDialog() {
    TextEditingController editNameCtrl = TextEditingController(text: widget.match.name);
    TextEditingController editNotesCtrl = TextEditingController(text: widget.match.notes);
    String editSurface = widget.match.surface;

    showDialog(
        context: context,
        builder: (context) {
          return StatefulBuilder(
              builder: (context, setDialogState) {
                return AlertDialog(
                  title: const Text('Upravit detaily'),
                  content: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        TextField(controller: editNameCtrl, decoration: const InputDecoration(labelText: 'Jméno hráče')),
                        const SizedBox(height: 16),
                        TextField(controller: editNotesCtrl, decoration: const InputDecoration(labelText: 'Dodatečné info (popisek)')),
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            Radio<String>(value: 'Asfalt', groupValue: editSurface, onChanged: (val) => setDialogState(() => editSurface = val!), activeColor: const Color(0xFF0084C9)),
                            const Text('Asfalt'),
                            Radio<String>(value: 'Led', groupValue: editSurface, onChanged: (val) => setDialogState(() => editSurface = val!), activeColor: const Color(0xFF0084C9)),
                            const Text('Led'),
                          ],
                        )
                      ],
                    ),
                  ),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(context), child: const Text('Zrušit')),
                    TextButton(
                      onPressed: () {
                        setState(() {
                          widget.match.name = editNameCtrl.text;
                          widget.match.notes = editNotesCtrl.text;
                          widget.match.surface = editSurface;
                        });
                        globalHistoryNotifier.value = List.from(globalHistoryNotifier.value);
                        Navigator.pop(context);
                      },
                      child: const Text('Uložit', style: TextStyle(color: Color(0xFF0084C9), fontWeight: FontWeight.bold)),
                    ),
                  ],
                );
              }
          );
        }
    );
  }

  Widget _buildSummaryBlock(int discIndex, bool isDark) {
    List<int> available = widget.match.scores[discIndex].any((s) => s == 5) ? [0, 2, 5, 10] : [0, 2, 4, 6, 8, 10];
    int blockTotal = 0;
    return Column(
      children: [
        for (int row = 0; row < 6; row++)
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: available.map((val) {
                  bool isHit = widget.match.scores[discIndex][row] == val;
                  if (isHit) blockTotal += val;
                  return Container(
                    margin: const EdgeInsets.all(1.0),
                    width: 12, height: 16,
                    decoration: BoxDecoration(color: isHit ? const Color(0xFF0084C9) : (isDark ? const Color(0xFF344265) : Colors.grey.shade300), borderRadius: BorderRadius.circular(3)),
                    child: Center(child: Text(val.toString(), style: TextStyle(fontSize: 7, color: isHit ? Colors.white : (isDark ? Colors.white : Colors.black87)))),
                  );
                }).toList(),
              ),
              Text('${widget.match.scores[discIndex][row] ?? 0}', style: TextStyle(fontSize: 11, color: isDark ? Colors.white : Colors.black87)),
            ],
          ),
        Padding(
          padding: const EdgeInsets.only(top: 2.0, bottom: 4.0),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Celkem', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: isDark ? Colors.white : Colors.black87)),
              Text('$blockTotal', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Color(0xFF0084C9))),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    bool isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Detail zápasu'),
        actions: [
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert),
            onSelected: (value) {
              if (value == 'delete') {
                globalHistoryNotifier.value = List.from(globalHistoryNotifier.value)..remove(widget.match);
                Navigator.pop(context);
              } else if (value == 'toggle') {
                setState(() => widget.match.includeInStats = !widget.match.includeInStats);
                globalHistoryNotifier.value = List.from(globalHistoryNotifier.value);
              } else if (value == 'edit') {
                _showEditDialog();
              }
            },
            itemBuilder: (context) => [
              const PopupMenuItem(value: 'edit', child: Text('Upravit detaily')),
              PopupMenuItem(value: 'toggle', child: Text(widget.match.includeInStats ? 'Vyřadit ze statistik' : 'Zařadit do statistik')),
              const PopupMenuItem(value: 'delete', child: Text('Smazat zápas', style: TextStyle(color: Colors.redAccent, fontWeight: FontWeight.bold))),
            ],
          )
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                child: Screenshot(
                  controller: _screenshotController,
                  child: Container(
                    color: isDark ? const Color(0xFF151016) : const Color(0xFFF5F7FA),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
                          child: Column(
                            children: [
                              Text(widget.match.name, style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: isDark ? Colors.white : Colors.black87)),
                              const SizedBox(height: 4),
                              Text('${widget.match.date} | ${widget.match.surface}', style: const TextStyle(color: Colors.grey, fontSize: 14)),
                              if (widget.match.notes.isNotEmpty) ...[
                                const SizedBox(height: 8),
                                Text('"${widget.match.notes}"', style: TextStyle(fontStyle: FontStyle.italic, color: isDark ? Colors.white70 : Colors.black54)),
                              ],
                              if (!widget.match.includeInStats)
                                const Padding(padding: EdgeInsets.only(top: 4.0), child: Text('(Nezapočítává se do statistik)', style: TextStyle(color: Colors.orangeAccent, fontSize: 12)))
                            ],
                          ),
                        ),
                        Divider(color: isDark ? const Color(0xFF344265) : Colors.grey.shade300, thickness: 1),

                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 10.0, vertical: 4.0),
                          child: Column(
                            children: [
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    child: Column(
                                      children: [
                                        Text('1. kolo', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: isDark ? Colors.white : Colors.black87)),
                                        const SizedBox(height: 4),
                                        _buildSummaryBlock(0, isDark), _buildSummaryBlock(1, isDark), _buildSummaryBlock(2, isDark), _buildSummaryBlock(3, isDark),
                                        Divider(color: isDark ? Colors.white24 : Colors.black12),
                                        Text('Součet 1. kola: ${widget.match.round1Total}', style: TextStyle(fontWeight: FontWeight.bold, color: isDark ? Colors.white : Colors.black87)),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      children: [
                                        Text('2. kolo', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: isDark ? Colors.white : Colors.black87)),
                                        const SizedBox(height: 4),
                                        _buildSummaryBlock(4, isDark), _buildSummaryBlock(5, isDark), _buildSummaryBlock(6, isDark), _buildSummaryBlock(7, isDark),
                                        Divider(color: isDark ? Colors.white24 : Colors.black12),
                                        Text('Součet 2. kola: ${widget.match.round2Total}', style: TextStyle(fontWeight: FontWeight.bold, color: isDark ? Colors.white : Colors.black87)),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        const Divider(color: Color(0xFF0084C9), thickness: 2, height: 2),
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8.0),
                          child: Text('Zápas celkem: ${widget.match.grandTotal}', style: const TextStyle(fontSize: 26, fontWeight: FontWeight.bold, color: Color(0xFF0084C9))),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),

            Container(
              color: isDark ? const Color(0xFF1E1822) : Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 8.0, horizontal: 16.0),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  IconButton(icon: Icon(Icons.arrow_back, color: isDark ? Colors.white : Colors.black87, size: 28), onPressed: () => Navigator.pop(context)),
                  Row(
                    children: [
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF344265)),
                        icon: const Icon(Icons.picture_as_pdf, color: Colors.white, size: 20),
                        label: const Text('PDF', style: TextStyle(color: Colors.white)),
                        onPressed: () => exportScreenshot(context, _screenshotController, 'vysledek_${widget.match.name}', true),
                      ),
                      const SizedBox(width: 8),
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF344265)),
                        icon: const Icon(Icons.image, color: Colors.white, size: 20),
                        label: const Text('PNG', style: TextStyle(color: Colors.white)),
                        onPressed: () => exportScreenshot(context, _screenshotController, 'vysledek_${widget.match.name}', false),
                      ),
                    ],
                  ),
                  IconButton(
                    icon: const Icon(Icons.share, color: Color(0xFF0084C9), size: 28),
                    onPressed: () => exportScreenshot(context, _screenshotController, 'vysledek_${widget.match.name}', false),
                  ),
                ],
              ),
            )
          ],
        ),
      ),
    );
  }
}

class ResultsListScreen extends StatefulWidget {
  final List<MatchData> history;
  const ResultsListScreen({super.key, required this.history});

  @override
  State<ResultsListScreen> createState() => _ResultsListScreenState();
}

class _ResultsListScreenState extends State<ResultsListScreen> {
  Set<MatchData> selectedMatches = {};

  @override
  Widget build(BuildContext context) {
    bool isDark = Theme.of(context).brightness == Brightness.dark;

    if (widget.history.isEmpty) {
      return Center(child: Text('Zatím nemáš žádné výsledky.', style: TextStyle(color: isDark ? Colors.grey : Colors.black54, fontSize: 18)));
    }
    List<MatchData> reversedHistory = widget.history.reversed.toList();

    return Column(
      children: [
        if (selectedMatches.isNotEmpty)
          Container(
            color: const Color(0xFF344265),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Vybráno: ${selectedMatches.length}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0084C9)),
                  onPressed: () {
                    Navigator.push(context, MaterialPageRoute(builder: (context) => CompareMatchesScreen(matches: selectedMatches.toList())));
                  },
                  child: const Text('Porovnat', style: TextStyle(color: Colors.white)),
                )
              ],
            ),
          ),
        Expanded(
          child: ListView.builder(
            itemCount: reversedHistory.length,
            itemBuilder: (context, index) {
              final match = reversedHistory[index];
              bool isSelected = selectedMatches.contains(match);

              return Card(
                color: isDark ? const Color(0xFF344265) : Colors.white,
                margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                elevation: isDark ? 1 : 3,
                child: ListTile(
                  leading: Checkbox(
                    value: isSelected,
                    activeColor: const Color(0xFF0084C9),
                    onChanged: (bool? val) {
                      setState(() {
                        if (val == true) selectedMatches.add(match);
                        else selectedMatches.remove(match);
                      });
                    },
                  ),
                  title: Text('${match.name} - ${match.grandTotal} bodů', style: TextStyle(fontWeight: FontWeight.bold, color: isDark ? Colors.white : Colors.black87)),
                  subtitle: Text(
                    '${match.date} | ${match.surface}' + (!match.includeInStats ? ' (Vyřazeno)' : ''),
                    style: TextStyle(color: match.includeInStats ? (isDark ? Colors.white70 : Colors.black54) : Colors.orangeAccent),
                  ),
                  trailing: Icon(Icons.chevron_right, color: isDark ? Colors.white : Colors.black87),
                  onTap: () {
                    if (selectedMatches.isNotEmpty) {
                      setState(() {
                        if (isSelected) selectedMatches.remove(match);
                        else selectedMatches.add(match);
                      });
                    } else {
                      Navigator.push(context, MaterialPageRoute(builder: (context) => ResultSummaryScreen(match: match)));
                    }
                  },
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}