
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:document_camera_frame/document_camera_frame.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:path_provider/path_provider.dart';
import 'package:gal/gal.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const InvoiceManagerApp());
}

const green = Color(0xFF168B50);
const orange = Color(0xFFFF861F);

class InvoiceManagerApp extends StatelessWidget {
  const InvoiceManagerApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Daily Invoice Manager',
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: green),
        scaffoldBackgroundColor: const Color(0xFFF5F8F5),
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
    final saved = prefs.getString('invoice_branches_v1');

    if (saved != null) {
      try {
        final decoded = jsonDecode(saved) as Map<String, dynamic>;
        branches = decoded.map(
          (key, value) => MapEntry(
            key,
            List<String>.from(value as List),
          ),
        );
      } catch (_) {
        branches = {};
      }
    }

    if (mounted) {
      setState(() => loading = false);
    }
  }

  Future<void> saveBranches() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      'invoice_branches_v1',
      jsonEncode(branches),
    );
  }

  Future<void> addBranch() async {
    final controller = TextEditingController();

    final name = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Add New Branch'),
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
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              final value = controller.text.trim();
              if (value.isNotEmpty) {
                Navigator.pop(dialogContext, value);
              }
            },
            child: const Text('Save Branch'),
          ),
        ],
      ),
    );

    controller.dispose();

    if (name == null || name.trim().isEmpty) return;

    if (branches.containsKey(name)) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Branch already exists')),
        );
      }
      return;
    }

    setState(() {
      branches[name] = [];
    });

    await saveBranches();
  }

  Future<void> openBranch(String name) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => BranchPage(
          branchName: name,
          initialImages: List<String>.from(branches[name] ?? []),
          onImagesChanged: (images) async {
            branches[name] = List<String>.from(images);
            await saveBranches();
          },
        ),
      ),
    );

    await loadBranches();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: green,
        foregroundColor: Colors.white,
        title: const Text(
          'Daily Invoice Manager',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(20),
              children: [
                const Text(
                  'Dashboard',
                  style: TextStyle(
                    fontSize: 27,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Manage your daily invoices',
                  style: TextStyle(color: Colors.grey),
                ),
                const SizedBox(height: 24),
                Container(
                  padding: const EdgeInsets.all(22),
                  decoration: BoxDecoration(
                    color: green,
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: const Row(
                    children: [
                      Icon(
                        Icons.receipt_long,
                        size: 45,
                        color: Colors.white,
                      ),
                      SizedBox(width: 15),
                      Expanded(
                        child: Text(
                          'Invoice Management\nOrganize your documents',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 28),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Branches',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    ElevatedButton.icon(
                      onPressed: addBranch,
                      icon: const Icon(Icons.add),
                      label: const Text('Add Branch'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: orange,
                        foregroundColor: Colors.white,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                if (branches.isEmpty)
                  const Card(
                    color: Colors.white,
                    child: Padding(
                      padding: EdgeInsets.all(30),
                      child: Column(
                        children: [
                          Icon(
                            Icons.store_outlined,
                            size: 48,
                            color: Colors.grey,
                          ),
                          SizedBox(height: 12),
                          Text(
                            'No branches added yet',
                            style: TextStyle(color: Colors.grey),
                          ),
                        ],
                      ),
                    ),
                  ),
                ...branches.entries.map(
                  (entry) => Card(
                    color: Colors.white,
                    child: ListTile(
                      leading: const CircleAvatar(
                        backgroundColor: Color(0xFFE4F3E9),
                        child: Icon(Icons.store, color: green),
                      ),
                      title: Text(
                        entry.key,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      subtitle: Text('${entry.value.length} invoices'),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => openBranch(entry.key),
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}

class BranchPage extends StatefulWidget {
  final String branchName;
  final List<String> initialImages;
  final Future<void> Function(List<String>) onImagesChanged;

  const BranchPage({
    super.key,
    required this.branchName,
    required this.initialImages,
    required this.onImagesChanged,
  });

  @override
  State<BranchPage> createState() => _BranchPageState();
}

class _BranchPageState extends State<BranchPage> {
  late List<String> images;
  bool scanning = false;

  @override
  void initState() {
    super.initState();
    images = List<String>.from(widget.initialImages);
  }

  Future<void> scanInvoice() async {
    if (scanning) return;

    setState(() => scanning = true);

    try {
      final result = await Navigator.push<DocumentCaptureData>(
        context,
        MaterialPageRoute(
          builder: (cameraContext) {
            final screenWidth = MediaQuery.of(cameraContext).size.width;
            final screenHeight = MediaQuery.of(cameraContext).size.height;

            return Scaffold(
              backgroundColor: Colors.black,
              body: SafeArea(
                child: DocumentCameraFrame(
                  frameWidth: screenWidth - 32,
                  frameHeight: screenHeight * 0.62,
                  uiMode: DocumentCameraUIMode.kiosk,
                  enableAutoCapture: true,
                  requireBothSides: false,
                  showCloseButton: true,
                  imageQuality: 95,
                  initialFlashMode: FlashMode.auto,
                  titleStyle: DocumentCameraTitleStyle(
                    title: const Text(
                      'Scan Invoice',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 21,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  instructionStyle: const DocumentCameraInstructionStyle(
                    showInstructionText: true,
                    frontSideInstruction:
                        'Place the invoice inside the frame',
                  ),
                  progressStyle: DocumentCameraProgressStyle(
                    progressIndicatorColor: orange,
                  ),
                  buttonStyle: DocumentCameraButtonStyle(
                    saveButtonText: 'Save Invoice',
                    retakeButtonText: 'Retake',
                    actionButtonStyle: ElevatedButton.styleFrom(
                      backgroundColor: green,
                      foregroundColor: Colors.white,
                    ),
                    retakeButtonStyle: ElevatedButton.styleFrom(
                      backgroundColor: orange,
                      foregroundColor: Colors.white,
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      );

      if (result == null) return;

      final sourcePath =
          result.frontImagePath ?? result.frontPreviewPath;

      if (sourcePath == null || sourcePath.isEmpty) {
        throw Exception('No scanned image was returned');
      }

      final sourceFile = File(sourcePath);

      if (!await sourceFile.exists()) {
        throw Exception('Scanned image file not found');
      }

      final appDirectory = await getApplicationDocumentsDirectory();

      final safeName = widget.branchName.replaceAll(
        RegExp(r'[^a-zA-Z0-9_-]'),
        '_',
      );

      final branchDirectory = Directory(
        '${appDirectory.path}/branches/$safeName',
      );

      await branchDirectory.create(recursive: true);

      final fileName =
          'invoice_${DateTime.now().microsecondsSinceEpoch}.jpg';

      final savedFile = await sourceFile.copy(
        '${branchDirectory.path}/$fileName',
      );

      images.add(savedFile.path);

      await widget.onImagesChanged(images);

      try {
        await Gal.putImage(savedFile.path);
      } catch (_) {
        // The invoice remains saved inside its branch.
      }

      if (mounted) {
        setState(() {});
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Invoice saved successfully'),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Scanner error: $e')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => scanning = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.branchName),
        backgroundColor: green,
        foregroundColor: Colors.white,
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: scanning ? null : scanInvoice,
        backgroundColor: orange,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.document_scanner),
        label: Text(scanning ? 'Scanning...' : 'Scan Invoice'),
      ),
      body: images.isEmpty
          ? const Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.folder_open,
                    size: 65,
                    color: orange,
                  ),
                  SizedBox(height: 15),
                  Text(
                    'No invoices available yet',
                    style: TextStyle(
                      fontSize: 18,
                      color: Colors.grey,
                    ),
                  ),
                  SizedBox(height: 65),
                ],
              ),
            )
          : GridView.builder(
              padding: const EdgeInsets.all(12),
              itemCount: images.length,
              gridDelegate:
                  const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                crossAxisSpacing: 12,
                mainAxisSpacing: 12,
              ),
              itemBuilder: (context, index) {
                final file = File(images[index]);

                return Card(
                  clipBehavior: Clip.antiAlias,
                  child: file.existsSync()
                      ? Image.file(
                          file,
                          fit: BoxFit.cover,
                        )
                      : const Center(
                          child: Icon(
                            Icons.broken_image,
                            color: Colors.grey,
                          ),
                        ),
                );
              },
            ),
    );
  }
}
