import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:gal/gal.dart';

void main() {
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
          seedColor: const Color(0xFF168B50),
        ),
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
  final List<String> branches = [];

  void addBranch() {
    final controller = TextEditingController();

    showDialog(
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
              final name = controller.text.trim();
              if (name.isNotEmpty) {
                setState(() => branches.add(name));
                Navigator.pop(dialogContext);
              }
            },
            child: const Text('Save Branch'),
          ),
        ],
      ),
    );
  }

  void openBranch(String branch) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => BranchPage(branchName: branch),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF168B50),
        foregroundColor: Colors.white,
        title: const Text(
          'Daily Invoice Manager',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
      body: ListView(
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
          const Text('Manage your daily invoices'),
          const SizedBox(height: 24),
          Container(
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              color: const Color(0xFF168B50),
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
                  backgroundColor: const Color(0xFFFF861F),
                  foregroundColor: Colors.white,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (branches.isEmpty)
            const Center(
              child: Padding(
                padding: EdgeInsets.all(30),
                child: Text('No branches added yet'),
              ),
            ),
          ...branches.map(
            (branch) => Card(
              color: Colors.white,
              child: ListTile(
                leading: const CircleAvatar(
                  backgroundColor: Color(0xFFE4F3E9),
                  child: Icon(
                    Icons.store,
                    color: Color(0xFF168B50),
                  ),
                ),
                title: Text(
                  branch,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                subtitle: const Text('View branch invoices'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => openBranch(branch),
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

  const BranchPage({
    super.key,
    required this.branchName,
  });

  @override
  State<BranchPage> createState() => _BranchPageState();
}

class _BranchPageState extends State<BranchPage> {
  final ImagePicker picker = ImagePicker();
  final List<XFile> invoices = [];
  bool isScanning = false;

  Future<void> scanInvoice() async {
    try {
      setState(() => isScanning = true);

      final XFile? photo = await picker.pickImage(
        source: ImageSource.camera,
        imageQuality: 90,
      );

      if (photo == null) return;

      await Gal.putImage(
        photo.path,
        album: 'Daily Invoice Manager',
      );

      if (!mounted) return;

      setState(() {
        invoices.insert(0, photo);
      });

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Invoice saved to gallery successfully!'),
        ),
      );
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error: $e')),
      );
    } finally {
      if (mounted) {
        setState(() => isScanning = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.branchName),
        backgroundColor: const Color(0xFF168B50),
        foregroundColor: Colors.white,
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: SizedBox(
              width: double.infinity,
              height: 55,
              child: ElevatedButton.icon(
                onPressed: isScanning ? null : scanInvoice,
                icon: const Icon(Icons.camera_alt),
                label: Text(
                  isScanning ? 'Opening Camera...' : 'Scan Invoice',
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFFF861F),
                  foregroundColor: Colors.white,
                ),
              ),
            ),
          ),
          Expanded(
            child: invoices.isEmpty
                ? const Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.folder_open,
                          size: 65,
                          color: Color(0xFFFF861F),
                        ),
                        SizedBox(height: 15),
                        Text(
                          'No invoices available yet',
                          style: TextStyle(color: Colors.grey),
                        ),
                      ],
                    ),
                  )
                : GridView.builder(
                    padding: const EdgeInsets.all(12),
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 2,
                      crossAxisSpacing: 12,
                      mainAxisSpacing: 12,
                    ),
                    itemCount: invoices.length,
                    itemBuilder: (context, index) {
                      return ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: Image.file(
                          File(invoices[index].path),
                          fit: BoxFit.cover,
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
