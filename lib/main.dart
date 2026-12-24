
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:cunning_document_scanner/cunning_document_scanner.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:path_provider/path_provider.dart';
import 'package:gal/gal.dart';
import 'package:google_mlkit_document_scanner/google_mlkit_document_scanner.dart';
const green = Color(0xFF168B50);
const orange = Color(0xFFFF861F);
const bg = Color(0xFFF5F7F6);

const branchesKey = 'invoice_branches_v1';
const recordsKey = 'invoice_records_v1';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const InvoiceManagerApp());
}

class InvoiceRecord {
  final String id;
  final String branch;
  final String supplier;
  final String date;
  final String notes;
  final List<String> images;

  InvoiceRecord({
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

class InvoiceStore {
  static Future<Map<String, List<String>>> loadBranches() async {
    final prefs = await SharedPreferences.getInstance();
    final result = <String, List<String>>{};

    // Read the original key without assuming its stored type.
    final original = prefs.get(branchesKey);

    if (original is String) {
      try {
        final decoded = jsonDecode(original);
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

    if (original is Map) {
      original.forEach((key, value) {
        if (value is List) {
          result[key.toString()] =
              value.map((e) => e.toString()).toList();
        }
      });
    }

    // Recover branches from the previous versions.
    final names = prefs.getStringList('invoice_branch_names_v1') ?? [];

    for (final name in names) {
      result.putIfAbsent(name, () => []);
    }

    // Recover branch names and image paths from the previous format.
    final oldRaw = prefs.get('invoice_branches_json');

    if (oldRaw is String) {
      try {
        final decoded = jsonDecode(oldRaw);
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

    // Recover image lists stored separately for each branch.
    for (final name in result.keys.toList()) {
      final oldImages = prefs.getStringList('branch_images_$name') ?? [];
      final combined = <String>{
        ...result[name] ?? [],
        ...oldImages,
      }.toList();

      result[name] = combined;
    }

    // Recover any branch-specific image keys even if the branch list is missing.
    for (final key in prefs.getKeys()) {
      if (key.startsWith('branch_images_')) {
        final name = key.substring('branch_images_'.length);
        final oldImages = prefs.getStringList(key) ?? [];
        result.putIfAbsent(name, () => []);
        result[name] = <String>{
          ...result[name] ?? [],
          ...oldImages,
        }.toList();
      }
    }

    return result;
  }

  static Future<void> saveBranches(
    Map<String, List<String>> branches,
  ) async {
    final prefs = await SharedPreferences.getInstance();

    final json = jsonEncode(branches);

    await prefs.setString(branchesKey, json);
    await prefs.setString('invoice_branches_json', json);
    await prefs.setStringList(
      'invoice_branch_names_v1',
      branches.keys.toList(),
    );

    // Keep compatibility with the existing branch image storage.
    for (final entry in branches.entries) {
      await prefs.setStringList(
        'branch_images_${entry.key}',
        entry.value,
      );
    }
  }

  static Future<List<InvoiceRecord>> loadRecords() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(recordsKey);

    if (raw == null) return [];

    try {
      final decoded = jsonDecode(raw) as List;
      return decoded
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

class InvoiceManagerApp extends StatelessWidget {
  const InvoiceManagerApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Daily Invoice Manager',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: green,
          primary: green,
          secondary: orange,
        ),
        scaffoldBackgroundColor: bg,
        appBarTheme: const AppBarTheme(
          backgroundColor: Colors.white,
          foregroundColor: green,
          elevation: 0,
        ),
      ),
      home: const MainNavigation(),
    );
  }
}

class MainNavigation extends StatefulWidget {
  const MainNavigation({super.key});

  @override
  State<MainNavigation> createState() => _MainNavigationState();
}

class _MainNavigationState extends State<MainNavigation> {
  int selected = 0;

  final pages = const [
    DashboardPage(),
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
        onDestinationSelected: (value) {
          setState(() => selected = value);
        },
        indicatorColor: green.withOpacity(.12),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.dashboard_outlined),
            selectedIcon: Icon(Icons.dashboard, color: green),
            label: 'Home',
          ),
          NavigationDestination(
            icon: Icon(Icons.store_outlined),
            selectedIcon: Icon(Icons.store, color: green),
            label: 'Branches',
          ),
          NavigationDestination(
            icon: Icon(Icons.folder_open_outlined),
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

class DashboardPage extends StatefulWidget {
  const DashboardPage({super.key});

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  Map<String, List<String>> branches = {};
  List<InvoiceRecord> records = [];
  bool loading = true;

  @override
  void initState() {
    super.initState();
    refresh();
  }

  Future<void> refresh() async {
    final b = await InvoiceStore.loadBranches();
    final r = await InvoiceStore.loadRecords();

    if (!mounted) return;

    setState(() {
      branches = b;
      records = r;
      loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Daily Invoice Manager',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        actions: [
          IconButton(
            onPressed: refresh,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: loading
          ? const Center(child: CircularProgressIndicator(color: green))
          : RefreshIndicator(
              onRefresh: refresh,
              child: ListView(
                padding: const EdgeInsets.all(18),
                children: [
                  Container(
                    padding: const EdgeInsets.all(22),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [green, Color(0xFF26A56B)],
                      ),
                      borderRadius: BorderRadius.circular(22),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Welcome back!',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 25,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 7),
                        const Text(
                          'Manage your invoices in one place.',
                          style: TextStyle(color: Colors.white70),
                        ),
                        const SizedBox(height: 22),
                        Row(
                          children: [
                            const Icon(
                              Icons.document_scanner_outlined,
                              color: Colors.white,
                              size: 43,
                            ),
                            const SizedBox(width: 12),
                            const Expanded(
                              child: Text(
                                'Fast and organized invoice scanning',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      Expanded(
                        child: _StatCard(
                          title: 'Branches',
                          value: '${branches.length}',
                          icon: Icons.store_outlined,
                          color: green,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _StatCard(
                          title: 'Invoices',
                          value: '${branches.values.fold<int>(0, (a, b) => a + b.length)}',
                          icon: Icons.description_outlined,
                          color: orange,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),
                  const Text(
                    'Quick Access',
                    style: TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 12),
                  _QuickCard(
                    icon: Icons.store,
                    title: 'Manage Branches',
                    subtitle: 'Add and open your branches',
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const BranchesPage(),
                        ),
                      ).then((_) => refresh());
                    },
                  ),
                  _QuickCard(
                    icon: Icons.folder_open,
                    title: 'Invoice Archive',
                    subtitle: 'Browse your saved invoices',
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const ArchivePage(),
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 22),
                  const Text(
                    'Your Branches',
                    style: TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 10),
                  if (branches.isEmpty)
                    const _EmptyState(
                      icon: Icons.store_outlined,
                      title: 'No branches yet',
                      subtitle: 'Add your first branch to get started.',
                    ),
                  ...branches.entries.map(
                    (entry) => _BranchTile(
                      name: entry.key,
                      count: entry.value.length,
                      onTap: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => BranchPage(
                              branchName: entry.key,
                            ),
                          ),
                        ).then((_) => refresh());
                      },
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}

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
      padding: const EdgeInsets.all(17),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(17),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 27),
          const SizedBox(height: 13),
          Text(
            value,
            style: const TextStyle(
              fontSize: 25,
              fontWeight: FontWeight.bold,
            ),
          ),
          Text(title, style: const TextStyle(color: Colors.black54)),
        ],
      ),
    );
  }
}

class _QuickCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _QuickCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      color: Colors.white,
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 10),
      child: ListTile(
        onTap: onTap,
        leading: CircleAvatar(
          backgroundColor: green.withOpacity(.10),
          child: Icon(icon, color: green),
        ),
        title: Text(
          title,
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        subtitle: Text(subtitle),
        trailing: const Icon(Icons.arrow_forward_ios, size: 16),
      ),
    );
  }
}

class _BranchTile extends StatelessWidget {
  final String name;
  final int count;
  final VoidCallback onTap;

  const _BranchTile({
    required this.name,
    required this.count,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      color: Colors.white,
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 9),
      child: ListTile(
        onTap: onTap,
        leading: const CircleAvatar(
          backgroundColor: Color(0xFFE7F3EC),
          child: Icon(Icons.store, color: green),
        ),
        title: Text(
          name,
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        subtitle: Text('$count invoices'),
        trailing: const Icon(Icons.chevron_right, color: orange),
      ),
    );
  }
}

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
    final result = await InvoiceStore.loadBranches();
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
        title: const Text('Add Branch'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'Branch Name',
            border: OutlineInputBorder(),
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
            child: const Text('Add'),
          ),
        ],
      ),
    );

    if (name == null) return;

    if (branches.containsKey(name)) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Branch already exists')),
      );
      return;
    }

    branches[name] = [];
    await InvoiceStore.saveBranches(branches);

    if (!mounted) return;
    setState(() {});
  }

  Future<void> deleteBranch(String name) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete Branch?'),
        content: Text(
          'Delete "$name" from the branch list? Existing invoice files will not be deleted.',
        ),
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
    await InvoiceStore.saveBranches(branches);

    if (!mounted) return;
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Manage Branches',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: addBranch,
        backgroundColor: orange,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text('Add Branch'),
      ),
      body: loading
          ? const Center(child: CircularProgressIndicator(color: green))
          : branches.isEmpty
              ? const _EmptyState(
                  icon: Icons.store_outlined,
                  title: 'No branches yet',
                  subtitle: 'Add a branch to start scanning invoices.',
                )
              : ListView(
                  padding: const EdgeInsets.all(16),
                  children: branches.entries.map((entry) {
                    return Card(
                      color: Colors.white,
                      elevation: 0,
                      margin: const EdgeInsets.only(bottom: 10),
                      child: ListTile(
                        leading: const CircleAvatar(
                          backgroundColor: Color(0xFFE7F3EC),
                          child: Icon(Icons.store, color: green),
                        ),
                        title: Text(
                          entry.key,
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        subtitle: Text('${entry.value.length} invoices'),
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => BranchPage(
                                branchName: entry.key,
                              ),
                            ),
                          ).then((_) => load());
                        },
                        trailing: PopupMenuButton<String>(
                          onSelected: (value) {
                            if (value == 'delete') {
                              deleteBranch(entry.key);
                            }
                          },
                          itemBuilder: (_) => const [
                            PopupMenuItem(
                              value: 'delete',
                              child: Text('Delete branch'),
                            ),
                          ],
                        ),
                      ),
                    );
                  }).toList(),
                ),
    );
  }
}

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

  @override
  void initState() {
    super.initState();
    loadImages();
  }

  Future<void> loadImages() async {
    final branches = await InvoiceStore.loadBranches();

    if (!mounted) return;

    setState(() {
      images = branches[widget.branchName] ?? [];
      loading = false;
    });
  }

  String safeFolderName(String name) =>
      name.replaceAll(RegExp(r'[^\w\- ]'), '_').trim();

  Future<void> scanInvoice() async {
    if (scanning) return;

    setState(() => scanning = true);

    try {
      final result = await CunningDocumentScanner.scanDocuments(
        noOfPages: 20,
      );

      if (result == null || result.images.isEmpty) {
        if (mounted) setState(() => scanning = false);
        return;
      }

      if (!mounted) return;

      final supplierController = TextEditingController();
      final notesController = TextEditingController();
      final dateController = TextEditingController(
        text: DateTime.now().toIso8601String().substring(0, 10),
      );

      final details = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Save Invoice'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: supplierController,
                  decoration: const InputDecoration(
                    labelText: 'Supplier Name',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: dateController,
                  decoration: const InputDecoration(
                    labelText: 'Invoice Date (YYYY-MM-DD)',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: notesController,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Notes (optional)',
                    border: OutlineInputBorder(),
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
              child: const Text('Save Invoice'),
            ),
          ],
        ),
      );

      if (details != true) {
        if (mounted) setState(() => scanning = false);
        return;
      }

      final appDirectory = await getApplicationDocumentsDirectory();

      final directory = Directory(
        '${appDirectory.path}/branches/${safeFolderName(widget.branchName)}',
      );

      await directory.create(recursive: true);

      final savedPaths = <String>[];

      for (int i = 0; i < result.images.length; i++) {
        final source = File(result.images[i]);

        if (!await source.exists()) continue;

        final timestamp = DateTime.now().microsecondsSinceEpoch;

        final destination = File(
          '${directory.path}/invoice_${timestamp}_$i.jpg',
        );

        await source.copy(destination.path);
        savedPaths.add(destination.path);

        try {
          await Gal.putImage(destination.path);
        } catch (e) {
          debugPrint('Gallery save error: $e');
        }
      }

      if (savedPaths.isEmpty) {
        throw Exception('No scanned images were saved.');
      }

      final branches = await InvoiceStore.loadBranches();

      final branchImages = branches[widget.branchName] ?? [];
      branchImages.addAll(savedPaths);
      branches[widget.branchName] = branchImages;

      await InvoiceStore.saveBranches(branches);

      final records = await InvoiceStore.loadRecords();

      records.insert(
        0,
        InvoiceRecord(
          id: DateTime.now().microsecondsSinceEpoch.toString(),
          branch: widget.branchName,
          supplier: supplierController.text.trim().isEmpty
              ? 'Unknown supplier'
              : supplierController.text.trim(),
          date: dateController.text.trim(),
          notes: notesController.text.trim(),
          images: savedPaths,
        ),
      );

      await InvoiceStore.saveRecords(records);

      if (!mounted) return;

      setState(() {
        images = branchImages;
        scanning = false;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Invoice saved successfully'),
          backgroundColor: green,
        ),
      );
    } catch (error) {
      if (!mounted) return;

      setState(() => scanning = false);

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Scanner error: $error'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  Future<void> deleteImage(int index) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete Invoice?'),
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
    final branches = await InvoiceStore.loadBranches();

    images.removeAt(index);
    branches[widget.branchName] = images;

    await InvoiceStore.saveBranches(branches);

    try {
      final file = File(path);
      if (await file.exists()) await file.delete();
    } catch (_) {}

    if (!mounted) return;
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.branchName,
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: scanning ? null : scanInvoice,
        backgroundColor: orange,
        foregroundColor: Colors.white,
        icon: scanning
            ? const SizedBox(
                height: 20,
                width: 20,
                child: CircularProgressIndicator(
                  color: Colors.white,
                  strokeWidth: 2,
                ),
              )
            : const Icon(Icons.document_scanner),
        label: Text(scanning ? 'Scanning...' : 'Scan Invoice'),
      ),
      body: loading
          ? const Center(child: CircularProgressIndicator(color: green))
          : images.isEmpty
              ? const _EmptyState(
                  icon: Icons.document_scanner_outlined,
                  title: 'No invoices yet',
                  subtitle: 'Tap Scan Invoice to scan your first document.',
                )
              : GridView.builder(
                  padding: const EdgeInsets.all(14),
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

                    return Card(
                      color: Colors.white,
                      clipBehavior: Clip.antiAlias,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          if (file.existsSync())
                            Image.file(file, fit: BoxFit.cover)
                          else
                            const Icon(Icons.broken_image),
                          Positioned(
                            right: 5,
                            top: 5,
                            child: IconButton(
                              onPressed: () => deleteImage(index),
                              icon: const Icon(
                                Icons.delete,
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
    final result = await InvoiceStore.loadRecords();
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

      final matchesBranch =
          branchFilter == 'All' || record.branch == branchFilter;

      return matchesQuery && matchesBranch;
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Invoice Archive',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        actions: [
          IconButton(onPressed: load, icon: const Icon(Icons.refresh)),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(14),
            child: TextField(
              onChanged: (value) => setState(() => query = value),
              decoration: InputDecoration(
                hintText: 'Search supplier or branch...',
                prefixIcon: const Icon(Icons.search, color: green),
                filled: true,
                fillColor: Colors.white,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: DropdownButtonFormField<String>(
              value: branchFilter,
              decoration: const InputDecoration(
                filled: true,
                fillColor: Colors.white,
                labelText: 'Filter by branch',
                border: OutlineInputBorder(),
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
                ? const _EmptyState(
                    icon: Icons.folder_open,
                    title: 'No invoices found',
                    subtitle: 'Your saved invoices will appear here.',
                  )
                : ListView.builder(
                    padding: const EdgeInsets.all(14),
                    itemCount: filtered.length,
                    itemBuilder: (context, index) {
                      final record = filtered[index];

                      return Card(
                        color: Colors.white,
                        elevation: 0,
                        margin: const EdgeInsets.only(bottom: 10),
                        child: ListTile(
                          leading: const CircleAvatar(
                            backgroundColor: Color(0xFFE7F3EC),
                            child: Icon(
                              Icons.description_outlined,
                              color: green,
                            ),
                          ),
                          title: Text(
                            record.supplier,
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          subtitle: Text(
                            '${record.branch} • ${record.date}',
                          ),
                          trailing: Text('${record.images.length} pages'),
                          onTap: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => InvoiceDetailsPage(
                                  record: record,
                                ),
                              ),
                            );
                          },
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

class InvoiceDetailsPage extends StatelessWidget {
  final InvoiceRecord record;

  const InvoiceDetailsPage({super.key, required this.record});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Invoice Details')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            record.supplier,
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 6),
          Text(record.branch),
          Text(record.date),
          if (record.notes.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text('Notes: ${record.notes}'),
          ],
          const SizedBox(height: 20),
          ...record.images.map((path) {
            final file = File(path);
            return Padding(
              padding: const EdgeInsets.only(bottom: 15),
              child: file.existsSync()
                  ? Image.file(file)
                  : const Text('Image unavailable'),
            );
          }),
        ],
      ),
    );
  }
}

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Settings',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Card(
            color: Colors.white,
            child: ListTile(
              leading: Icon(Icons.description_outlined, color: green),
              title: Text('Daily Invoice Manager'),
              subtitle: Text('Invoice management application'),
            ),
          ),
          const Card(
            color: Colors.white,
            child: ListTile(
              leading: Icon(Icons.phone_android, color: green),
              title: Text('Storage'),
              subtitle: Text('Invoices are stored locally on this device.'),
            ),
          ),
          const Card(
            color: Colors.white,
            child: ListTile(
              leading: Icon(Icons.info_outline, color: green),
              title: Text('Version'),
              subtitle: Text('1.0.0'),
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;

  const _EmptyState({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 58, color: green),
            const SizedBox(height: 12),
            Text(
              title,
              style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.bold,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 6),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.black54),
            ),
          ],
        ),
      ),
    );
  }
}
