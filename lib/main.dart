
Future<void> scanInvoice() async {
  if (scanning) return;

  setState(() => scanning = true);

  DocumentScanner? scanner;

  try {
    scanner = DocumentScanner(
      options: DocumentScannerOptions(
        documentFormats: {DocumentFormat.jpeg},
        mode: ScannerMode.full,
        pageLimit: 20,
        isGalleryImport: true,
      ),
    );

    final result = await scanner.scanDocument();
    final scannedImages = result.images;

    if (scannedImages == null || scannedImages.isEmpty) {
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

    if (details != true) return;

    final appDirectory = await getApplicationDocumentsDirectory();

    final directory = Directory(
      '${appDirectory.path}/branches/${safeFolderName(widget.branchName)}',
    );

    await directory.create(recursive: true);

    final savedPaths = <String>[];

    for (int i = 0; i < scannedImages.length; i++) {
      final source = File(scannedImages[i]);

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
    });

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Invoice saved successfully'),
        backgroundColor: green,
      ),
    );
  } catch (error) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Scanner error: $error'),
        backgroundColor: Colors.red,
      ),
    );
  } finally {
    await scanner?.close();

    if (mounted) {
      setState(() => scanning = false);
    }
  }
}
