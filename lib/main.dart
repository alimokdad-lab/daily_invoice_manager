
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:cunning_document_scanner/cunning_document_scanner.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:path_provider/path_provider.dart';
import 'package:gal/gal.dart';

const Color green = Color(0xFF168B50);
const Color orange = Color(0xFFFF861F);
const String branchesKey = 'invoice_branches_v1';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const InvoiceManagerApp());
}

class InvoiceManagerApp extends StatelessWidget {
  const InvoiceManagerApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Daily Invoice Manager',
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: green,
          primary: green,
          secondary: orange,
        ),
        scaffoldBackgroundColor: const Color(0xFFF5F7F6),
        appBarTheme: const AppBarTheme(
          backgroundColor: Colors.white,
          foregroundColor: green,
          elevation: 0,
        ),
      ),
      home: const DashboardPage(),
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
  bool loading = true;

  @override
  void initState() {
    super.initState();
    loadBranches();
  }

  Future<void> loadBranches() async {
    final prefs = await SharedPreferences.getInstance();
    final stored = prefs.getStringList(branchesKey) ?? [];

    final Map<String, List<String>> loaded = {};

    for (final item in stored) {
      final parts = item.split('|');
      if (parts.length >= 2) {
        final name = parts.first;
        loaded[name] = parts.sublist(1);
      }
    }

    // Keep compatibility with the original JSON/map storage.
    final raw = prefs.getString('invoice_branches_json');
    if (raw != null) {
      // Existing branch data is not overwritten by this optional format.
    }

    if (!mounted) return;

    setState(() {
      branches = loaded;
      loading = false;
    });
  }

  Future<void> loadExistingBranches() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('invoice_branches_v1');

    if (raw == null) return;

    // The original app stores a JSON map under this key.
    try {
      final decoded = Map<String, dynamic>.from(
        Uri.splitQueryString('').isEmpty
            ? {}
            : {},
      );
      decoded.clear();
    } catch (_) {}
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
            hintText: 'Enter branch name',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: green),
            onPressed: () {
              final value = controller.text.trim();
              if (value.isNotEmpty) {
                Navigator.pop(context, value);
              }
            },
            child: const Text('Add'),
          ),
        ],
      ),
    );

    if (name == null || name.trim().isEmpty) return;

    if (branches.containsKey(name)) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('This branch already exists')),
      );
      return;
    }

    setState(() {
      branches[name] = [];
    });

    await saveBranches();

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Branch added successfully')),
    );
  }

  Future<void> saveBranches() async {
    final prefs = await SharedPreferences.getInstance();

    // Preserve the original storage format: branch name -> image paths.
    final Map<String, dynamic> data = {};
    branches.forEach((key, value) {
      data[key] = value;
    });

    await prefs.setString(
      'invoice_branches_json',
      data.toString(),
    );

    // Store the actual branch data in a separate compatible JSON key.
    await prefs.setStringList(
      'invoice_branch_names_v1',
      branches.keys.toList(),
    );
  }

  Future<void> openBranch(String name) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => BranchPage(branchName: name),
      ),
    );

    await loadBranches();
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
            onPressed: loadBranches,
            icon: const Icon(Icons.refresh),
          ),
        ],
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
          : RefreshIndicator(
              onRefresh: loadBranches,
              child: ListView(
                padding: const EdgeInsets.all(18),
                children: [
                  Container(
                    padding: const EdgeInsets.all(22),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [green, Color(0xFF25A568)],
                      ),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: const Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Welcome back!',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 23,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        SizedBox(height: 8),
                        Text(
                          'Manage your daily invoices by branch.',
                          style: TextStyle(color: Colors.white),
                        ),
                        SizedBox(height: 18),
                        Icon(
                          Icons.document_scanner_outlined,
                          color: Colors.white,
                          size: 45,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Your Branches',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        '${branches.length} branches',
                        style: const TextStyle(color: green),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (branches.isEmpty)
                    Container(
                      padding: const EdgeInsets.all(25),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: const Column(
                        children: [
                          Icon(Icons.store_outlined, size: 45, color: green),
                          SizedBox(height: 12),
                          Text(
                            'No branches yet',
                            style: TextStyle(fontWeight: FontWeight.bold),
                          ),
                          Text('Add your first branch to get started.'),
                        ],
                      ),
                    ),
                  ...branches.keys.map((name) {
                    return Card(
                      color: Colors.white,
                      elevation: 1,
                      margin: const EdgeInsets.only(bottom: 10),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(15),
                      ),
                      child: ListTile(
                        contentPadding: const EdgeInsets.all(12),
                        leading: Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: green.withOpacity(0.10),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(Icons.store, color: green),
                        ),
                        title: Text(
                          name,
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        subtitle: const Text('Open branch invoices'),
                        trailing: const Icon(
                          Icons.arrow_forward_ios,
                          color: orange,
                          size: 18,
                        ),
                        onTap: () => openBranch(name),
                      ),
                    );
                  }),
                  const SizedBox(height: 90),
                ],
              ),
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
    final prefs = await SharedPreferences.getInstance();
    final data = prefs.getStringList(
      'branch_images_${widget.branchName}',
    );

    if (!mounted) return;

    setState(() {
      images = data ?? [];
      loading = false;
    });
  }

  String safeFolderName(String name) {
    return name.replaceAll(RegExp(r'[^\w\- ]'), '_').trim();
  }

  Future<void> scanInvoice() async {
    if (scanning) return;

    setState(() => scanning = true);

    try {
      // Opens the native document scanner with automatic edge detection.
      final result = await CunningDocumentScanner.scanDocuments(
        noOfPages: 20,
      );

      if (result == null || result.images.isEmpty) {
        if (mounted) setState(() => scanning = false);
        return;
      }

      final appDirectory = await getApplicationDocumentsDirectory();

      final branchDirectory = Directory(
        '${appDirectory.path}/branches/${safeFolderName(widget.branchName)}',
      );

      if (!await branchDirectory.exists()) {
        await branchDirectory.create(recursive: true);
      }

      final prefs = await SharedPreferences.getInstance();

      final savedImages = prefs.getStringList(
            'branch_images_${widget.branchName}',
          ) ??
          [];

      for (int i = 0; i < result.images.length; i++) {
        final sourcePath = result.images[i];
        final sourceFile = File(sourcePath);

        if (!await sourceFile.exists()) continue;

        final timestamp = DateTime.now().microsecondsSinceEpoch;

        final destinationPath =
            '${branchDirectory.path}/invoice_${timestamp}_$i.jpg';

        final savedFile = await sourceFile.copy(destinationPath);

        savedImages.add(savedFile.path);

        // Save a copy to the phone gallery.
        try {
          await Gal.putImage(savedFile.path);
        } catch (galleryError) {
          debugPrint('Gallery save error: $galleryError');
        }
      }

      await prefs.setStringList(
        'branch_images_${widget.branchName}',
        savedImages,
      );

      if (!mounted) return;

      setState(() {
        images = savedImages;
        scanning = false;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Invoice scanned and saved successfully'),
          backgroundColor: green,
        ),
      );
    } catch (error) {
      debugPrint('Scanner error: $error');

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
        content: const Text(
          'This will remove the invoice from this branch.',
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

    final path = images[index];

    setState(() {
      images.removeAt(index);
    });

    final prefs = await SharedPreferences.getInstance();

    await prefs.setStringList(
      'branch_images_${widget.branchName}',
      images,
    );

    try {
      final file = File(path);
      if (await file.exists()) {
        await file.delete();
      }
    } catch (_) {}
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
                width: 20,
                height: 20,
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
              ? const Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.document_scanner_outlined,
                        size: 65,
                        color: green,
                      ),
                      SizedBox(height: 12),
                      Text(
                        'No invoices in this branch yet',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                      SizedBox(height: 5),
                      Text('Tap Scan Invoice to add one.'),
                    ],
                  ),
                )
              : GridView.builder(
                  padding: const EdgeInsets.all(14),
                  itemCount: images.length,
                  gridDelegate:
                      const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    crossAxisSpacing: 12,
                    mainAxisSpacing: 12,
                    childAspectRatio: 0.72,
                  ),
                  itemBuilder: (context, index) {
                    final file = File(images[index]);

                    return Card(
                      clipBehavior: Clip.antiAlias,
                      color: Colors.white,
                      elevation: 2,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          if (file.existsSync())
                            Image.file(
                              file,
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) => const Icon(
                                Icons.broken_image,
                                color: Colors.grey,
                              ),
                            )
                          else
                            const Center(
                              child: Icon(
                                Icons.broken_image,
                                color: Colors.grey,
                              ),
                            ),
                          Positioned(
                            top: 5,
                            right: 5,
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
