
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:path_provider/path_provider.dart';
import 'package:gal/gal.dart';
import 'package:paper_document_scanner/paper_document_scanner.dart';
import 'package:audioplayers/audioplayers.dart';

const green = Color(0xFF168B50);
const darkGreen = Color(0xFF105B38);
const orange = Color(0xFFFF861F);
const background = Color(0xFFF4F7F5);
const branchesKey = 'invoice_branches_v1';
const recordsKey = 'invoice_records_v1';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const InvoiceApp());
}

// DATA

class InvoiceRecord {
  final String id;
  final String branch;
  final String supplier;
  final String date;
  final String notes;
  final List<String> images;

  const InvoiceRecord({
    required this.id,
    required this.branch,
    required this.supplier,
    required this.date,
    required this.notes,
    required this.images,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'branch': branch,
        'supplier': supplier,
        'date': date,
        'notes': notes,
        'images': images,
      };

  factory InvoiceRecord.fromJson(Map<String, dynamic> json) {
    return InvoiceRecord(
      id: json['id']?.toString() ?? '',
      branch: json['branch']?.toString() ?? '',
      supplier: json['supplier']?.toString() ?? 'Unknown supplier',
      date: json['date']?.toString() ?? '',
      notes: json['notes']?.toString() ?? '',
      images: List<String>.from(json['images'] ?? []),
    );
  }
}

class Store {
  static Future<Map<String, List<String>>> branches() async {
    final prefs = await SharedPreferences.getInstance();
    final result = <String, List<String>>{};

    void read(dynamic raw) {
      try {
        final decoded = raw is String ? jsonDecode(raw) : raw;
        if (decoded is Map) {
          decoded.forEach((key, value) {
            if (value is List) {
              result[key.toString()] =
                  value.map((e) => e.toString()).toList();
            }
          });
        }
      } catch (_) {}
    }

    read(prefs.get(branchesKey));
    read(prefs.get('invoice_branches_json'));

    for (final name
        in prefs.getStringList('invoice_branch_names_v1') ?? []) {
      result.putIfAbsent(name, () => []);
    }

    for (final key in prefs.getKeys()) {
      if (key.startsWith('branch_images_')) {
        final name = key.substring('branch_images_'.length);
        result.putIfAbsent(name, () => []);
        result[name] = {
          ...result[name]!,
          ...?prefs.getStringList(key),
        }.toList();
      }
    }

    return result;
  }

  static Future<void> saveBranches(
    Map<String, List<String>> data,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = jsonEncode(data);

    await prefs.setString(branchesKey, raw);
    await prefs.setString('invoice_branches_json', raw);
    await prefs.setStringList(
      'invoice_branch_names_v1',
      data.keys.toList(),
    );

    for (final entry in data.entries) {
      await prefs.setStringList(
        'branch_images_${entry.key}',
        entry.value,
      );
    }
  }

  static Future<List<InvoiceRecord>> records() async {
    final prefs = await SharedPreferences.getInstance();

    try {
      final raw = prefs.getString(recordsKey);
      if (raw == null) return [];

      return (jsonDecode(raw) as List)
          .map((e) => InvoiceRecord.fromJson(
                Map<String, dynamic>.from(e),
              ))
          .toList();
    } catch (_) {
      return [];
    }
  }

  static Future<void> saveRecords(List<InvoiceRecord> records) async {
    final prefs = await SharedPreferences.getInstance();

    await prefs.setString(
      recordsKey,
      jsonEncode(records.map((e) => e.toJson()).toList()),
    );
  }
}

// APP

class InvoiceApp extends StatelessWidget {
  const InvoiceApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Daily Invoice Manager',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        scaffoldBackgroundColor: background,
        colorScheme: ColorScheme.fromSeed(
          seedColor: green,
          primary: green,
          secondary: orange,
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: background,
          foregroundColor: darkGreen,
          elevation: 0,
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: Colors.white,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide.none,
          ),
        ),
      ),
      home: const MainScreen(),
    );
  }
}

class MainScreen extends StatefulWidget {
  const MainScreen({super.key});

  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> {
  int selected = 0;

  final pages = const [
    HomePage(),
    BranchesPage(),
    ArchivePage(),
    SettingsPage(),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: selected,
        children: pages,
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: selected,
        backgroundColor: Colors.white,
        indicatorColor: green.withOpacity(.12),
        onDestinationSelected: (value) {
          setState(() => selected = value);
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home, color: green),
            label: 'Home',
          ),
          NavigationDestination(
            icon: Icon(Icons.store_outlined),
            selectedIcon: Icon(Icons.store, color: green),
            label: 'Branches',
          ),
          NavigationDestination(
            icon: Icon(Icons.folder_outlined),
            selectedIcon: Icon(Icons.folder, color: green),
            label: 'Archive',
          ),
          NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            selectedIcon: Icon(Icons.settings, color: green),
            label: 'Settings',
          ),
        ],
      ),
    );
  }
}

// HOME

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  Map<String, List<String>> branches = {};
  List<InvoiceRecord> records = [];
  bool loading = true;
  String selectedBranch = 'All Branches';

  @override
  void initState() {
    super.initState();
    refresh();
  }

  Future<void> refresh() async {
    final branchData = await Store.branches();
    final invoiceData = await Store.records();

    if (!mounted) return;

    setState(() {
      branches = branchData;
      records = invoiceData;
      if (selectedBranch != 'All Branches' &&
          !branches.containsKey(selectedBranch)) {
        selectedBranch = 'All Branches';
      }
      loading = false;
    });
  }

  Future<void> openPage(Widget page) async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => page),
    );
    await refresh();
  }

  Future<void> openScan() async {
    if (branches.isEmpty) {
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Add a branch first'),
          content: const Text(
            'Create a branch before scanning and saving an invoice.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Continue'),
            ),
          ],
        ),
      );
      if (!mounted) return;
      await openPage(const BranchesPage());
      return;
    }

    String? branchName = selectedBranch == 'All Branches'
        ? null
        : selectedBranch;

    if (branchName == null) {
      branchName = await showDialog<String>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Choose a branch'),
          content: SizedBox(
            width: double.maxFinite,
            child: ListView(
              shrinkWrap: true,
              children: branches.keys.map((name) {
                return ListTile(
                  leading: const Icon(Icons.store_outlined, color: green),
                  title: Text(name),
                  onTap: () => Navigator.pop(dialogContext, name),
                );
              }).toList(),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
          ],
        ),
      );
    }

    if (branchName == null || !mounted) return;
    await openPage(BranchPage(branchName: branchName));
  }

  Widget quickCard({
    required IconData icon,
    required String title,
    required String subtitle,
    required Color color,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(19),
        child: InkWell(
          borderRadius: BorderRadius.circular(19),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 16, 12, 15),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: color.withOpacity(.11),
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: Icon(icon, color: color, size: 23),
                ),
                const SizedBox(height: 12),
                Text(
                  title,
                  style: const TextStyle(
                    color: darkGreen,
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.black54,
                    fontSize: 11,
                    height: 1.25,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget recentInvoice(InvoiceRecord record) {
    final firstImage =
        record.images.isNotEmpty ? File(record.images.first) : null;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(17),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 5,
        ),
        onTap: () => openPage(InvoiceDetailsPage(record: record)),
        leading: ClipRRect(
          borderRadius: BorderRadius.circular(11),
          child: Container(
            width: 48,
            height: 52,
            color: const Color(0xFFEAF3ED),
            child: firstImage != null && firstImage.existsSync()
                ? Image.file(firstImage, fit: BoxFit.cover)
                : const Icon(Icons.receipt_long, color: green),
          ),
        ),
        title: Text(
          record.supplier,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontWeight: FontWeight.w800,
            color: darkGreen,
          ),
        ),
        subtitle: Text(
          '${record.branch}  •  ${record.date}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        trailing: const Icon(
          Icons.chevron_right,
          color: orange,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final visibleRecords = selectedBranch == 'All Branches'
        ? records
        : records.where((record) => record.branch == selectedBranch).toList();

    final visibleBranches = selectedBranch == 'All Branches'
        ? branches.entries.toList()
        : branches.entries
            .where((entry) => entry.key == selectedBranch)
            .toList();

    return Scaffold(
      backgroundColor: background,
      body: loading
          ? const Center(child: CircularProgressIndicator(color: green))
          : RefreshIndicator(
              color: green,
              onRefresh: refresh,
              child: ListView(
                padding: EdgeInsets.zero,
                children: [
                  Stack(
                    clipBehavior: Clip.hardEdge,
                    children: [
                      Container(
                        width: double.infinity,
                        padding: EdgeInsets.fromLTRB(
                          21,
                          MediaQuery.of(context).padding.top + 18,
                          21,
                          28,
                        ),
                        decoration: const BoxDecoration(
                          gradient: LinearGradient(
                            colors: [darkGreen, green],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          borderRadius: BorderRadius.vertical(
                            bottom: Radius.circular(30),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const Expanded(
                                  child: Text(
                                    'DAILY INVOICE MANAGER',
                                    style: TextStyle(
                                      color: Colors.white70,
                                      fontSize: 11,
                                      letterSpacing: 1.7,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                                IconButton(
                                  onPressed: refresh,
                                  icon: const Icon(
                                    Icons.refresh_rounded,
                                    color: Colors.white,
                                  ),
                                  tooltip: 'Refresh',
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            const Text(
                              'Manage your invoices\nwith ease.',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 27,
                                height: 1.15,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                            const SizedBox(height: 22),
                            Container(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 14),
                              decoration: BoxDecoration(
                                color: Colors.white.withOpacity(.16),
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: Colors.white.withOpacity(.25),
                                ),
                              ),
                              child: DropdownButtonHideUnderline(
                                child: DropdownButton<String>(
                                  value: selectedBranch,
                                  isExpanded: true,
                                  dropdownColor: darkGreen,
                                  icon: const Icon(
                                    Icons.keyboard_arrow_down_rounded,
                                    color: Colors.white,
                                  ),
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w700,
                                  ),
                                  items: [
                                    const DropdownMenuItem(
                                      value: 'All Branches',
                                      child: Text('All Branches'),
                                    ),
                                    ...branches.keys.map(
                                      (name) => DropdownMenuItem(
                                        value: name,
                                        child: Text(name),
                                      ),
                                    ),
                                  ],
                                  onChanged: (value) {
                                    if (value != null) {
                                      setState(() => selectedBranch = value);
                                    }
                                  },
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Positioned(
                        right: -35,
                        bottom: -80,
                        child: IgnorePointer(
                          child: Container(
                            width: 150,
                            height: 110,
                            decoration: BoxDecoration(
                              color: orange.withOpacity(.92),
                              borderRadius: BorderRadius.circular(80),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 19, 18, 24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          width: double.infinity,
                          height: 62,
                          child: FilledButton.icon(
                            onPressed: openScan,
                            icon: const Icon(
                              Icons.document_scanner_rounded,
                              size: 25,
                            ),
                            label: const Text(
                              'Scan Invoice',
                              style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            style: FilledButton.styleFrom(
                              backgroundColor: orange,
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(17),
                              ),
                              elevation: 1,
                            ),
                          ),
                        ),
                        const SizedBox(height: 22),
                        Row(
                          children: [
                            quickCard(
                              icon: Icons.archive_outlined,
                              title: 'Archive',
                              subtitle: 'All saved invoices',
                              color: green,
                              onTap: () => openPage(const ArchivePage()),
                            ),
                            const SizedBox(width: 12),
                            quickCard(
                              icon: Icons.store_mall_directory_outlined,
                              title: 'Branches',
                              subtitle: 'Manage your branches',
                              color: orange,
                              onTap: () => openPage(const BranchesPage()),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            quickCard(
                              icon: Icons.search_rounded,
                              title: 'Search',
                              subtitle: 'Find an invoice',
                              color: const Color(0xFF3979B9),
                              onTap: () => openPage(const ArchivePage()),
                            ),
                            const SizedBox(width: 12),
                            quickCard(
                              icon: Icons.settings_outlined,
                              title: 'Settings',
                              subtitle: 'App information',
                              color: const Color(0xFF7B61A8),
                              onTap: () => openPage(const SettingsPage()),
                            ),
                          ],
                        ),
                        const SizedBox(height: 25),
                        Row(
                          children: [
                            const Expanded(
                              child: Text(
                                'Recent Invoices',
                                style: TextStyle(
                                  fontSize: 19,
                                  fontWeight: FontWeight.w900,
                                  color: darkGreen,
                                ),
                              ),
                            ),
                            TextButton(
                              onPressed: () => openPage(const ArchivePage()),
                              child: const Text(
                                'View all',
                                style: TextStyle(
                                  color: green,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 5),
                        if (visibleRecords.isEmpty)
                          const _Empty(
                            icon: Icons.receipt_long_outlined,
                            title: 'No recent invoices',
                            subtitle:
                                'Your saved invoices will appear here.',
                          )
                        else
                          ...visibleRecords.take(3).map(recentInvoice),
                        const SizedBox(height: 18),
                        Row(
                          children: [
                            const Expanded(
                              child: Text(
                                'Your Branches',
                                style: TextStyle(
                                  fontSize: 19,
                                  fontWeight: FontWeight.w900,
                                  color: darkGreen,
                                ),
                              ),
                            ),
                            TextButton(
                              onPressed: () =>
                                  openPage(const BranchesPage()),
                              child: const Text(
                                'Manage',
                                style: TextStyle(
                                  color: green,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 5),
                        if (visibleBranches.isEmpty)
                          const _Empty(
                            icon: Icons.store_outlined,
                            title: 'No branches yet',
                            subtitle:
                                'Add your first branch to get started.',
                          )
                        else
                          ...visibleBranches.map(
                            (entry) => _BranchCard(
                              name: entry.key,
                              count: entry.value.length,
                              onTap: () => openPage(
                                BranchPage(branchName: entry.key),
                              ),
                            ),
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

// BRANCHES

class BranchesPage extends StatefulWidget {
  const BranchesPage({super.key});

  @override
  State<BranchesPage> createState() => _BranchesPageState();
}

class _BranchesPageState extends State<BranchesPage> {
  Map<String, List<String>> branches = {};
  bool loading = true;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    final result = await Store.branches();

    if (!mounted) return;

    setState(() {
      branches = result;
      loading = false;
    });
  }

  Future<void> addBranch() async {
    final controller = TextEditingController();

    final name = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('New branch'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(
            hintText: 'Branch name',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (controller.text.trim().isNotEmpty) {
                Navigator.pop(context, controller.text.trim());
              }
            },
            child: const Text('Add branch'),
          ),
        ],
      ),
    );

    controller.dispose();

    if (name == null) return;

    if (branches.keys.any(
      (e) => e.toLowerCase() == name.toLowerCase(),
    )) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('This branch already exists.')),
      );
      return;
    }

    branches[name] = [];
    await Store.saveBranches(branches);

    if (mounted) setState(() {});
  }

  Future<void> deleteBranch(String name) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete branch?'),
        content: Text('Remove "$name" from your branch list?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    branches.remove(name);
    await Store.saveBranches(branches);

    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Branches',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: addBranch,
        backgroundColor: orange,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text('New branch'),
      ),
      body: loading
          ? const Center(child: CircularProgressIndicator(color: green))
          : branches.isEmpty
              ? const _Empty(
                  icon: Icons.store_outlined,
                  title: 'No branches yet',
                  subtitle: 'Create a branch to start organizing invoices.',
                )
              : ListView(
                  padding: const EdgeInsets.all(16),
                  children: branches.entries.map((entry) {
                    return _BranchCard(
                      name: entry.key,
                      count: entry.value.length,
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => BranchPage(
                            branchName: entry.key,
                          ),
                        ),
                      ).then((_) => load()),
                      trailing: PopupMenuButton<String>(
                        onSelected: (_) => deleteBranch(entry.key),
                        itemBuilder: (_) => const [
                          PopupMenuItem(
                            value: 'delete',
                            child: Text('Delete branch'),
                          ),
                        ],
                      ),
                    );
                  }).toList(),
                ),
    );
  }
}

// BRANCH INVOICES + NEW SCANNER

class BranchPage extends StatefulWidget {
  final String branchName;

  const BranchPage({super.key, required this.branchName});

  @override
  State<BranchPage> createState() => _BranchPageState();
}

class _BranchPageState extends State<BranchPage> {
  List<String> images = [];
  bool loading = true;
  bool scanning = false;

  final AudioPlayer _shutterPlayer = AudioPlayer();

  void _captureWithSound(VoidCallback onCapture) {
    unawaited(
      _shutterPlayer.play(
        AssetSource('audio/camera_shutter.wav'),
      ),
    );

    onCapture();
  }

  @override
  void initState() {
    super.initState();
    loadImages();
  }

  @override
  void dispose() {
    _shutterPlayer.dispose();
    super.dispose();
  }

  Future<void> loadImages() async {
    final data = await Store.branches();

    if (!mounted) return;

    setState(() {
      images = data[widget.branchName] ?? [];
      loading = false;
    });
  }

  String safeFolderName(String name) =>
      name.replaceAll(RegExp(r'[^\w\- ]'), '_').trim();

  Future<void> scanInvoice() async {
    if (scanning) return;

    setState(() => scanning = true);

    try {
      final result = await PaperScanner.open(
        context,
        options: const PaperScannerOptions(
          enableLiveDetection: false,
          autoCapture: false,
          initialFilter: ScanFilter.enhance,
          maxPages: 20,
          minPages: 1,
          outputPdf: false,
          confirmAfterCapture: true,
        ),
        style: PaperScannerStyle(
          accentColor: green,
          captureButtonBuilder: (context, onCapture, busy) {
            return GestureDetector(
              onTap: busy
                  ? null
                  : () {
                      _captureWithSound(onCapture);
                    },
              child: Container(
                width: 76,
                height: 76,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: busy ? Colors.grey : Colors.white,
                  border: Border.all(
                    color: green,
                    width: 4,
                  ),
                ),
                child: Center(
                  child: Container(
                    width: 58,
                    height: 58,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: busy ? Colors.grey : green,
                    ),
                    child: const Icon(
                      Icons.camera_alt,
                      color: Colors.white,
                      size: 27,
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      );

      final scannedImages = result?.imagePaths ?? <String>[];

      if (scannedImages.isEmpty || !mounted) return;

      final supplierController = TextEditingController();
      final notesController = TextEditingController();
      final dateController = TextEditingController(
        text: DateTime.now().toIso8601String().substring(0, 10),
      );

      try {
        final save = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Save invoice'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: supplierController,
                    decoration: const InputDecoration(
                      labelText: 'Supplier name',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: dateController,
                    decoration: const InputDecoration(
                      labelText: 'Invoice date',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: notesController,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: 'Notes (optional)',
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Save invoice'),
              ),
            ],
          ),
        );

        if (save != true) return;

        final appDir = await getApplicationDocumentsDirectory();

        final folder = Directory(
          '${appDir.path}/branches/${safeFolderName(widget.branchName)}',
        );

        await folder.create(recursive: true);

        final timestamp = DateTime.now().microsecondsSinceEpoch;
        final savedPaths = <String>[];

        for (int i = 0; i < scannedImages.length; i++) {
          final source = File(scannedImages[i]);

          if (!await source.exists()) continue;

          final destination = File(
            '${folder.path}/invoice_${timestamp}_$i.jpg',
          );

          await source.copy(destination.path);

          savedPaths.add(destination.path);

          try {
            await Gal.putImage(destination.path);
          } catch (e) {
            debugPrint('Gallery save error: $e');

            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text('Gallery save failed: $e'),
                  backgroundColor: Colors.red,
                ),
              );
            }
          }
        }

        if (savedPaths.isEmpty) {
          throw Exception('No scanned images were saved.');
        }

        final data = await Store.branches();
        final branchImages = data[widget.branchName] ?? [];

        branchImages.addAll(savedPaths);
        data[widget.branchName] = branchImages;

        await Store.saveBranches(data);

        final records = await Store.records();

        records.insert(
          0,
          InvoiceRecord(
            id: timestamp.toString(),
            branch: widget.branchName,
            supplier: supplierController.text.trim().isEmpty
                ? 'Unknown supplier'
                : supplierController.text.trim(),
            date: dateController.text.trim(),
            notes: notesController.text.trim(),
            images: savedPaths,
          ),
        );

        await Store.saveRecords(records);

        if (!mounted) return;

        setState(() {
          images = branchImages;
        });

        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Invoice saved successfully'),
            backgroundColor: green,
          ),
        );
      } finally {
        supplierController.dispose();
        notesController.dispose();
        dateController.dispose();
      }
    } catch (error) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Scanner error: $error'),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      if (mounted) {
        setState(() => scanning = false);
      }
    }
  }

  Future<void> deleteImage(int index) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete image?'),
        content: const Text('Remove this image from the branch?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    final path = images[index];
    final data = await Store.branches();

    images.removeAt(index);
    data[widget.branchName] = images;

    await Store.saveBranches(data);

    try {
      final file = File(path);
      if (await file.exists()) await file.delete();
    } catch (_) {}

    if (mounted) setState(() {});
  }

  void openBranchImages(int index) {
    if (images.isEmpty) return;

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => FullScreenImageViewer(
          images: images,
          initialIndex: index,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.branchName,
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: scanning ? null : scanInvoice,
        backgroundColor: orange,
        foregroundColor: Colors.white,
        icon: scanning
            ? const SizedBox(
                height: 19,
                width: 19,
                child: CircularProgressIndicator(
                  color: Colors.white,
                  strokeWidth: 2,
                ),
              )
            : const Icon(Icons.document_scanner),
        label: Text(scanning ? 'Scanning...' : 'Scan invoice'),
      ),
      body: loading
          ? const Center(child: CircularProgressIndicator(color: green))
          : images.isEmpty
              ? const _Empty(
                  icon: Icons.document_scanner_outlined,
                  title: 'No invoices yet',
                  subtitle: 'Tap Scan invoice to scan your first document.',
                )
              : GridView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: images.length,
                  gridDelegate:
                      const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    crossAxisSpacing: 12,
                    mainAxisSpacing: 12,
                    childAspectRatio: .72,
                  ),
                  itemBuilder: (context, index) {
                    final file = File(images[index]);

                    return ClipRRect(
                      borderRadius: BorderRadius.circular(17),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          Material(
                            color: Colors.white,
                            child: InkWell(
                              onTap: () => openBranchImages(index),
                              child: file.existsSync()
                                  ? Image.file(
                                      file,
                                      fit: BoxFit.cover,
                                    )
                                  : const Icon(Icons.broken_image),
                            ),
                          ),
                          Positioned(
                            top: 6,
                            right: 6,
                            child: IconButton(
                              onPressed: () => deleteImage(index),
                              icon: const Icon(
                                Icons.delete_outline,
                                color: Colors.white,
                              ),
                              style: IconButton.styleFrom(
                                backgroundColor: Colors.black54,
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
    );
  }
}

// ARCHIVE

class ArchivePage extends StatefulWidget {
  const ArchivePage({super.key});

  @override
  State<ArchivePage> createState() => _ArchivePageState();
}

class _ArchivePageState extends State<ArchivePage> {
  List<InvoiceRecord> records = [];
  String query = '';
  String branchFilter = 'All';

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    final result = await Store.records();

    if (!mounted) return;

    setState(() => records = result);
  }

  @override
  Widget build(BuildContext context) {
    final branches = records.map((e) => e.branch).toSet().toList();

    final filtered = records.where((record) {
      final matchesQuery =
          record.supplier.toLowerCase().contains(query.toLowerCase()) ||
          record.branch.toLowerCase().contains(query.toLowerCase());

      return matchesQuery &&
          (branchFilter == 'All' || record.branch == branchFilter);
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Invoice archive',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        actions: [
          IconButton(onPressed: load, icon: const Icon(Icons.refresh)),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: TextField(
              onChanged: (value) => setState(() => query = value),
              decoration: const InputDecoration(
                hintText: 'Search supplier or branch...',
                prefixIcon: Icon(Icons.search, color: green),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: DropdownButtonFormField<String>(
              value: branchFilter,
              decoration: const InputDecoration(
                labelText: 'Filter by branch',
              ),
              items: [
                const DropdownMenuItem(
                  value: 'All',
                  child: Text('All branches'),
                ),
                ...branches.map(
                  (branch) => DropdownMenuItem(
                    value: branch,
                    child: Text(branch),
                  ),
                ),
              ],
              onChanged: (value) {
                setState(() => branchFilter = value ?? 'All');
              },
            ),
          ),
          const SizedBox(height: 10),
          Expanded(
            child: filtered.isEmpty
                ? const _Empty(
                    icon: Icons.folder_open,
                    title: 'No invoices found',
                    subtitle: 'Your saved invoices will appear here.',
                  )
                : ListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: filtered.length,
                    itemBuilder: (context, index) {
                      final record = filtered[index];

                      return _ActionTile(
                        icon: Icons.receipt_long,
                        title: record.supplier,
                        subtitle:
                            '${record.branch} • ${record.date} • ${record.images.length} pages',
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => InvoiceDetailsPage(
                              record: record,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

// INVOICE DETAILS

class InvoiceDetailsPage extends StatelessWidget {
  final InvoiceRecord record;

  const InvoiceDetailsPage({super.key, required this.record});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Invoice details')),
      body: ListView(
        padding: const EdgeInsets.all(18),
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  record.supplier,
                  style: const TextStyle(
                    fontSize: 23,
                    fontWeight: FontWeight.w800,
                    color: darkGreen,
                  ),
                ),
                const SizedBox(height: 12),
                _DetailRow('Branch', record.branch),
                _DetailRow('Date', record.date),
                if (record.notes.isNotEmpty)
                  _DetailRow('Notes', record.notes),
                _DetailRow('Pages', '${record.images.length}'),
              ],
            ),
          ),
          const SizedBox(height: 20),
          const _SectionTitle('Scanned pages'),
          const SizedBox(height: 12),
          ...record.images.asMap().entries.map((entry) {
            final index = entry.key;
            final path = entry.value;
            final file = File(path);

            return Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: Material(
                  color: Colors.white,
                  child: InkWell(
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => FullScreenImageViewer(
                            images: record.images,
                            initialIndex: index,
                          ),
                        ),
                      );
                    },
                    child: file.existsSync()
                        ? Image.file(file)
                        : const Padding(
                            padding: EdgeInsets.all(20),
                            child: Text('Image unavailable'),
                          ),
                  ),
                ),
              ),
            );
          }),
        ],
      ),
    );
  }
}

// FULL SCREEN IMAGE VIEWER

class FullScreenImageViewer extends StatefulWidget {
  final List<String> images;
  final int initialIndex;

  const FullScreenImageViewer({
    super.key,
    required this.images,
    this.initialIndex = 0,
  });

  @override
  State<FullScreenImageViewer> createState() =>
      _FullScreenImageViewerState();
}

class _FullScreenImageViewerState
    extends State<FullScreenImageViewer> {
  late final PageController _controller;
  late int currentIndex;

  @override
  void initState() {
    super.initState();

    currentIndex = widget.initialIndex;
    _controller = PageController(
      initialPage: widget.initialIndex,
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(
          '${currentIndex + 1} / ${widget.images.length}',
          style: const TextStyle(color: Colors.white),
        ),
      ),
      body: PageView.builder(
        controller: _controller,
        itemCount: widget.images.length,
        onPageChanged: (index) {
          setState(() => currentIndex = index);
        },
        itemBuilder: (context, index) {
          final file = File(widget.images[index]);

          return Center(
            child: file.existsSync()
                ? InteractiveViewer(
                    minScale: 1,
                    maxScale: 5,
                    child: Image.file(
                      file,
                      fit: BoxFit.contain,
                    ),
                  )
                : const Icon(
                    Icons.broken_image,
                    color: Colors.white,
                    size: 60,
                  ),
          );
        },
      ),
    );
  }
}

// SETTINGS

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Settings',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: const [
          _ActionTile(
            icon: Icons.description_outlined,
            title: 'Daily Invoice Manager',
            subtitle: 'Invoice management application',
          ),
          _ActionTile(
            icon: Icons.phone_android,
            title: 'Local storage',
            subtitle: 'Invoices are stored on this device.',
          ),
          _ActionTile(
            icon: Icons.info_outline,
            title: 'Application version',
            subtitle: '1.0.0',
          ),
        ],
      ),
    );
  }
}

// REUSABLE UI

class _StatCard extends StatelessWidget {
  final String title;
  final String value;
  final IconData icon;
  final Color color;

  const _StatCard({
    required this.title,
    required this.value,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(19),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 27),
          const SizedBox(height: 14),
          Text(
            value,
            style: const TextStyle(
              fontSize: 27,
              fontWeight: FontWeight.w800,
            ),
          ),
          Text(title, style: const TextStyle(color: Colors.black54)),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final String title;

  const _SectionTitle(this.title);

  @override
  Widget build(BuildContext context) {
    return Text(
      title,
      style: const TextStyle(
        fontSize: 19,
        fontWeight: FontWeight.w800,
        color: darkGreen,
      ),
    );
  }
}

class _ActionTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;

  const _ActionTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(17),
      ),
      child: ListTile(
        onTap: onTap,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 15,
          vertical: 5,
        ),
        leading: CircleAvatar(
          backgroundColor: green.withOpacity(.10),
          child: Icon(icon, color: green),
        ),
        title: Text(
          title,
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        subtitle: Text(subtitle),
        trailing: const Icon(
          Icons.chevron_right,
          color: orange,
        ),
      ),
    );
  }
}

class _BranchCard extends StatelessWidget {
  final String name;
  final int count;
  final VoidCallback onTap;
  final Widget? trailing;

  const _BranchCard({
    required this.name,
    required this.count,
    required this.onTap,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(17),
      ),
      child: ListTile(
        onTap: onTap,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 15,
          vertical: 5,
        ),
        leading: const CircleAvatar(
          backgroundColor: Color(0xFFE8F3EC),
          child: Icon(Icons.store, color: green),
        ),
        title: Text(
          name,
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        subtitle: Text('$count scanned pages'),
        trailing: trailing ??
            const Icon(
              Icons.arrow_forward_ios,
              size: 16,
              color: orange,
            ),
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  final String label;
  final String value;

  const _DetailRow(this.label, this.value);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 9),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 75,
            child: Text(
              label,
              style: const TextStyle(color: Colors.black54),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;

  const _Empty({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(35),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 55, color: green),
          const SizedBox(height: 13),
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 7),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.black54),
          ),
        ],
      ),
    );
  }
}
