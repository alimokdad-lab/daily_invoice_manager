
import 'package:flutter/material.dart';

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
            hintText: 'Enter branch name',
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
          const Text(
            'Manage your daily invoices',
            style: TextStyle(color: Colors.grey),
          ),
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
            Container(
              padding: const EdgeInsets.all(30),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
              ),
              child: const Column(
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

class BranchPage extends StatelessWidget {
  final String branchName;

  const BranchPage({
    super.key,
    required this.branchName,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(branchName),
        backgroundColor: const Color(0xFF168B50),
        foregroundColor: Colors.white,
      ),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(
              Icons.folder_open,
              size: 65,
              color: Color(0xFFFF861F),
            ),
            const SizedBox(height: 15),
            Text(
              '$branchName Invoice Archive',
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'No invoices available yet',
              style: TextStyle(color: Colors.grey),
            ),
          ],
        ),
      ),
    );
  }
}
