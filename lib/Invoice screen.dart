import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:excel/excel.dart' as xl;
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

void main() {
  runApp(const InvoiceGeneratorApp());
}

class InvoiceGeneratorApp extends StatelessWidget {
  const InvoiceGeneratorApp({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Invoice Generator',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        primarySwatch: Colors.green,
        useMaterial3: true,
        scaffoldBackgroundColor: Colors.white,
        appBarTheme: const AppBarTheme(
          backgroundColor: Colors.green,
          foregroundColor: Colors.white,
          elevation: 2,
        ),
        cardTheme: const CardThemeData(
          color: Colors.white,
          elevation: 2,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(12)),
          ),
        ),
        elevatedButtonTheme: ElevatedButtonThemeData(
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.green,
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            padding: const EdgeInsets.all(16),
          ),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(
            foregroundColor: Colors.green,
            side: const BorderSide(color: Colors.green),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            padding: const EdgeInsets.all(16),
          ),
        ),
        inputDecorationTheme: InputDecorationTheme(
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: Colors.green),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: Colors.green, width: 2),
          ),
          labelStyle: const TextStyle(color: Colors.green),
        ),
        textButtonTheme: TextButtonThemeData(
          style: TextButton.styleFrom(foregroundColor: Colors.green),
        ),
        chipTheme: ChipThemeData(
          backgroundColor: Colors.green.shade100,
          labelStyle: const TextStyle(color: Colors.green),
        ),
      ),
      home: const InvoiceHomePage(),
    );
  }
}

// ============================================================================
// DATA MODELS
// ============================================================================

class InvoiceItem {
  String description;
  int quantity;
  double unitPrice;

  InvoiceItem({
    required this.description,
    required this.quantity,
    required this.unitPrice,
  });

  double get lineTotal => quantity * unitPrice;

  Map<String, dynamic> toJson() => {
    'description': description,
    'quantity': quantity,
    'unitPrice': unitPrice,
  };

  factory InvoiceItem.fromJson(Map<String, dynamic> json) => InvoiceItem(
    description: json['description'] ?? '',
    quantity: json['quantity'] ?? 1,
    unitPrice: (json['unitPrice'] ?? 0.0).toDouble(),
  );
}

class Invoice {
  String id;
  String type;
  String companyName; // NEW: Company Name
  String senderName;
  String senderAddress;
  String senderContact;
  String recipientName;
  String recipientAddress;
  String recipientContact;
  String invoiceNumber;
  DateTime date;
  DateTime dueDate;
  List<InvoiceItem> items;
  double taxPercent;
  double discount;
  String discountType;
  String currency;
  DateTime createdAt;

  Invoice({
    required this.id,
    required this.type,
    required this.companyName,
    required this.senderName,
    required this.senderAddress,
    required this.senderContact,
    required this.recipientName,
    required this.recipientAddress,
    required this.recipientContact,
    required this.invoiceNumber,
    required this.date,
    required this.dueDate,
    required this.items,
    required this.taxPercent,
    required this.discount,
    required this.discountType,
    required this.currency,
    required this.createdAt,
  });

  double get subtotal => items.fold(0.0, (sum, item) => sum + item.lineTotal);

  double get taxAmount => subtotal * (taxPercent / 100);

  double get discountAmount {
    if (discountType == 'percent') {
      return subtotal * (discount / 100);
    }
    return discount;
  }

  double get grandTotal => subtotal + taxAmount - discountAmount;

  Map<String, dynamic> toJson() => {
    'id': id,
    'type': type,
    'companyName': companyName,
    'senderName': senderName,
    'senderAddress': senderAddress,
    'senderContact': senderContact,
    'recipientName': recipientName,
    'recipientAddress': recipientAddress,
    'recipientContact': recipientContact,
    'invoiceNumber': invoiceNumber,
    'date': date.toIso8601String(),
    'dueDate': dueDate.toIso8601String(),
    'items': items.map((item) => item.toJson()).toList(),
    'taxPercent': taxPercent,
    'discount': discount,
    'discountType': discountType,
    'currency': currency,
    'createdAt': createdAt.toIso8601String(),
  };

  factory Invoice.fromJson(Map<String, dynamic> json) => Invoice(
    id: json['id'] ?? '',
    type: json['type'] ?? 'Company',
    companyName: json['companyName'] ?? '',
    senderName: json['senderName'] ?? '',
    senderAddress: json['senderAddress'] ?? '',
    senderContact: json['senderContact'] ?? '',
    recipientName: json['recipientName'] ?? '',
    recipientAddress: json['recipientAddress'] ?? '',
    recipientContact: json['recipientContact'] ?? '',
    invoiceNumber: json['invoiceNumber'] ?? '',
    date: DateTime.parse(json['date']),
    dueDate: DateTime.parse(json['dueDate']),
    items: (json['items'] as List)
        .map((item) => InvoiceItem.fromJson(item))
        .toList(),
    taxPercent: (json['taxPercent'] ?? 0.0).toDouble(),
    discount: (json['discount'] ?? 0.0).toDouble(),
    discountType: json['discountType'] ?? 'fixed',
    currency: json['currency'] ?? 'USD',
    createdAt: DateTime.parse(json['createdAt']),
  );
}

// ============================================================================
// PERSISTENCE HELPERS
// ============================================================================

const String INVOICES_KEY = 'invoices_v1';

Future<List<Invoice>> loadInvoicesFromPrefs() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    final String? jsonString = prefs.getString(INVOICES_KEY);
    if (jsonString == null) return [];

    final List<dynamic> jsonList = jsonDecode(jsonString);
    return jsonList.map((json) => Invoice.fromJson(json)).toList();
  } catch (e) {
    debugPrint('Error loading invoices: $e');
    return [];
  }
}

Future<bool> saveInvoicesToPrefs(List<Invoice> invoices) async {
  try {
    final prefs = await SharedPreferences.getInstance();
    final jsonList = invoices.map((invoice) => invoice.toJson()).toList();
    final jsonString = jsonEncode(jsonList);
    return await prefs.setString(INVOICES_KEY, jsonString);
  } catch (e) {
    debugPrint('Error saving invoices: $e');
    return false;
  }
}

Future<bool> deleteInvoice(String id) async {
  try {
    final invoices = await loadInvoicesFromPrefs();
    invoices.removeWhere((invoice) => invoice.id == id);
    return await saveInvoicesToPrefs(invoices);
  } catch (e) {
    debugPrint('Error deleting invoice: $e');
    return false;
  }
}

// ============================================================================
// INVOICE NUMBER GENERATOR
// ============================================================================

String generateInvoiceNumber() {
  final now = DateTime.now();
  final dateStr = DateFormat('yyyyMMdd').format(now);
  final random = (DateTime.now().millisecondsSinceEpoch % 10000)
      .toString()
      .padLeft(4, '0');
  return 'INV-$dateStr-$random';
}

// ============================================================================
// EXPORT FUNCTIONS
// ============================================================================

Future<void> exportToPdf(BuildContext context, Invoice invoice) async {
  try {
    final pdf = pw.Document();
    final dateFormat = DateFormat('MMM dd, yyyy');
    final currencyFormat = NumberFormat.currency(symbol: '\$');

    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        build: (pw.Context context) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              // Header
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(
                        'INVOICE',
                        style: pw.TextStyle(
                          fontSize: 32,
                          fontWeight: pw.FontWeight.bold,
                          color: PdfColors.green800,
                        ),
                      ),
                      pw.SizedBox(height: 4),
                      pw.Text(
                        'Type: ${invoice.type}',
                        style: const pw.TextStyle(
                          fontSize: 12,
                          color: PdfColors.green700,
                        ),
                      ),
                    ],
                  ),
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.end,
                    children: [
                      pw.Text(
                        invoice.invoiceNumber,
                        style: pw.TextStyle(
                          fontSize: 16,
                          fontWeight: pw.FontWeight.bold,
                          color: PdfColors.green800,
                        ),
                      ),
                      pw.SizedBox(height: 4),
                      pw.Text(
                        'Date: ${dateFormat.format(invoice.date)}',
                        style: const pw.TextStyle(fontSize: 10),
                      ),
                      pw.Text(
                        'Due: ${dateFormat.format(invoice.dueDate)}',
                        style: const pw.TextStyle(fontSize: 10),
                      ),
                    ],
                  ),
                ],
              ),
              pw.SizedBox(height: 30),

              // From/To Section
              pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Expanded(
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text(
                          'FROM:',
                          style: pw.TextStyle(
                            fontWeight: pw.FontWeight.bold,
                            fontSize: 12,
                            color: PdfColors.green800,
                          ),
                        ),
                        pw.SizedBox(height: 4),
                        if (invoice.companyName.isNotEmpty)
                          pw.Text(
                            invoice.companyName,
                            style: pw.TextStyle(
                              fontSize: 12,
                              fontWeight: pw.FontWeight.bold,
                            ),
                          ),
                        pw.Text(
                          invoice.senderName,
                          style: const pw.TextStyle(fontSize: 11),
                        ),
                        pw.Text(
                          invoice.senderAddress,
                          style: const pw.TextStyle(fontSize: 10),
                        ),
                        pw.Text(
                          invoice.senderContact,
                          style: const pw.TextStyle(fontSize: 10),
                        ),
                      ],
                    ),
                  ),
                  pw.SizedBox(width: 20),
                  pw.Expanded(
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text(
                          'TO:',
                          style: pw.TextStyle(
                            fontWeight: pw.FontWeight.bold,
                            fontSize: 12,
                            color: PdfColors.green800,
                          ),
                        ),
                        pw.SizedBox(height: 4),
                        pw.Text(
                          invoice.recipientName,
                          style: const pw.TextStyle(fontSize: 11),
                        ),
                        pw.Text(
                          invoice.recipientAddress,
                          style: const pw.TextStyle(fontSize: 10),
                        ),
                        pw.Text(
                          invoice.recipientContact,
                          style: const pw.TextStyle(fontSize: 10),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              pw.SizedBox(height: 30),

              // Items Table
              pw.Table(
                border: pw.TableBorder.all(color: PdfColors.green300),
                children: [
                  // Header
                  pw.TableRow(
                    decoration: const pw.BoxDecoration(
                      color: PdfColors.green100,
                    ),
                    children: [
                      pw.Padding(
                        padding: const pw.EdgeInsets.all(8),
                        child: pw.Text(
                          'Description',
                          style: pw.TextStyle(
                            fontWeight: pw.FontWeight.bold,
                            color: PdfColors.green900,
                          ),
                        ),
                      ),
                      pw.Padding(
                        padding: const pw.EdgeInsets.all(8),
                        child: pw.Text(
                          'Qty',
                          style: pw.TextStyle(
                            fontWeight: pw.FontWeight.bold,
                            color: PdfColors.green900,
                          ),
                        ),
                      ),
                      pw.Padding(
                        padding: const pw.EdgeInsets.all(8),
                        child: pw.Text(
                          'Unit Price',
                          style: pw.TextStyle(
                            fontWeight: pw.FontWeight.bold,
                            color: PdfColors.green900,
                          ),
                        ),
                      ),
                      pw.Padding(
                        padding: const pw.EdgeInsets.all(8),
                        child: pw.Text(
                          'Total',
                          style: pw.TextStyle(
                            fontWeight: pw.FontWeight.bold,
                            color: PdfColors.green900,
                          ),
                        ),
                      ),
                    ],
                  ),
                  // Items
                  ...invoice.items.map(
                        (item) => pw.TableRow(
                      children: [
                        pw.Padding(
                          padding: const pw.EdgeInsets.all(8),
                          child: pw.Text(item.description),
                        ),
                        pw.Padding(
                          padding: const pw.EdgeInsets.all(8),
                          child: pw.Text(item.quantity.toString()),
                        ),
                        pw.Padding(
                          padding: const pw.EdgeInsets.all(8),
                          child: pw.Text(currencyFormat.format(item.unitPrice)),
                        ),
                        pw.Padding(
                          padding: const pw.EdgeInsets.all(8),
                          child: pw.Text(currencyFormat.format(item.lineTotal)),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              pw.SizedBox(height: 20),

              // Totals
              pw.Align(
                alignment: pw.Alignment.centerRight,
                child: pw.Container(
                  width: 250,
                  child: pw.Column(
                    children: [
                      pw.Row(
                        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                        children: [
                          pw.Text('Subtotal:'),
                          pw.Text(currencyFormat.format(invoice.subtotal)),
                        ],
                      ),
                      pw.SizedBox(height: 4),
                      pw.Row(
                        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                        children: [
                          pw.Text('Tax (${invoice.taxPercent}%):'),
                          pw.Text(currencyFormat.format(invoice.taxAmount)),
                        ],
                      ),
                      pw.SizedBox(height: 4),
                      pw.Row(
                        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                        children: [
                          pw.Text(
                            'Discount${invoice.discountType == 'percent' ? ' (${invoice.discount}%)' : ''}:',
                          ),
                          pw.Text(
                            currencyFormat.format(invoice.discountAmount),
                          ),
                        ],
                      ),
                      pw.Divider(),
                      pw.Row(
                        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                        children: [
                          pw.Text(
                            'TOTAL:',
                            style: pw.TextStyle(
                              fontWeight: pw.FontWeight.bold,
                              fontSize: 14,
                              color: PdfColors.green800,
                            ),
                          ),
                          pw.Text(
                            currencyFormat.format(invoice.grandTotal),
                            style: pw.TextStyle(
                              fontWeight: pw.FontWeight.bold,
                              fontSize: 14,
                              color: PdfColors.green800,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              pw.Spacer(),

              // Footer
              pw.Divider(color: PdfColors.green300),
              pw.Center(
                child: pw.Text(
                  'Thank you for your business!',
                  style: pw.TextStyle(fontSize: 10, color: PdfColors.green700),
                ),
              ),
            ],
          );
        },
      ),
    );

    await Printing.sharePdf(
      bytes: await pdf.save(),
      filename: '${invoice.invoiceNumber}.pdf',
    );

    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('PDF exported successfully!')),
      );
    }
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Error exporting PDF: $e')));
    }
  }
}

Future<void> exportToExcel(BuildContext context, Invoice invoice) async {
  try {
    final excel = xl.Excel.createExcel();
    final sheet = excel['Invoice'];

    final currencyFormat = NumberFormat.currency(symbol: '\$');
    final dateFormat = DateFormat('MMM dd, yyyy');

    int row = 0;

    // Title
    sheet.cell(xl.CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: row))
      ..value = 'INVOICE'
      ..cellStyle = xl.CellStyle(bold: true, fontSize: 20);
    row += 2;

    // Invoice Info
    sheet
        .cell(xl.CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: row))
        .value =
    'Invoice Number:';
    sheet
        .cell(xl.CellIndex.indexByColumnRow(columnIndex: 1, rowIndex: row))
        .value =
        invoice.invoiceNumber;
    row++;

    sheet
        .cell(xl.CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: row))
        .value =
    'Type:';
    sheet
        .cell(xl.CellIndex.indexByColumnRow(columnIndex: 1, rowIndex: row))
        .value =
        invoice.type;
    row++;

    sheet
        .cell(xl.CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: row))
        .value =
    'Date:';
    sheet
        .cell(xl.CellIndex.indexByColumnRow(columnIndex: 1, rowIndex: row))
        .value = dateFormat.format(
      invoice.date,
    );
    row++;

    sheet
        .cell(xl.CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: row))
        .value =
    'Due Date:';
    sheet
        .cell(xl.CellIndex.indexByColumnRow(columnIndex: 1, rowIndex: row))
        .value = dateFormat.format(
      invoice.dueDate,
    );
    row += 2;

    // From Section
    sheet.cell(xl.CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: row))
      ..value = 'FROM:'
      ..cellStyle = xl.CellStyle(bold: true);
    row++;
    if (invoice.companyName.isNotEmpty) {
      sheet
          .cell(xl.CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: row))
          .value = invoice
          .companyName;
      row++;
    }
    sheet
        .cell(xl.CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: row))
        .value =
        invoice.senderName;
    row++;
    sheet
        .cell(xl.CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: row))
        .value =
        invoice.senderAddress;
    row++;
    sheet
        .cell(xl.CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: row))
        .value =
        invoice.senderContact;
    row += 2;

    // To Section
    sheet.cell(xl.CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: row))
      ..value = 'TO:'
      ..cellStyle = xl.CellStyle(bold: true);
    row++;
    sheet
        .cell(xl.CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: row))
        .value =
        invoice.recipientName;
    row++;
    sheet
        .cell(xl.CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: row))
        .value =
        invoice.recipientAddress;
    row++;
    sheet
        .cell(xl.CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: row))
        .value =
        invoice.recipientContact;
    row += 2;

    // Items Header
    final headerStyle = xl.CellStyle(bold: true);
    sheet.cell(xl.CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: row))
      ..value = 'Description'
      ..cellStyle = headerStyle;
    sheet.cell(xl.CellIndex.indexByColumnRow(columnIndex: 1, rowIndex: row))
      ..value = 'Quantity'
      ..cellStyle = headerStyle;
    sheet.cell(xl.CellIndex.indexByColumnRow(columnIndex: 2, rowIndex: row))
      ..value = 'Unit Price'
      ..cellStyle = headerStyle;
    sheet.cell(xl.CellIndex.indexByColumnRow(columnIndex: 3, rowIndex: row))
      ..value = 'Total'
      ..cellStyle = headerStyle;
    row++;

    // Items Data
    for (final item in invoice.items) {
      sheet
          .cell(xl.CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: row))
          .value = item
          .description;
      sheet
          .cell(xl.CellIndex.indexByColumnRow(columnIndex: 1, rowIndex: row))
          .value = item
          .quantity;
      sheet
          .cell(xl.CellIndex.indexByColumnRow(columnIndex: 2, rowIndex: row))
          .value = item
          .unitPrice;
      sheet
          .cell(xl.CellIndex.indexByColumnRow(columnIndex: 3, rowIndex: row))
          .value = item
          .lineTotal;
      row++;
    }
    row++;

    // Totals
    sheet.cell(xl.CellIndex.indexByColumnRow(columnIndex: 2, rowIndex: row))
      ..value = 'Subtotal:'
      ..cellStyle = xl.CellStyle(bold: true);
    sheet
        .cell(xl.CellIndex.indexByColumnRow(columnIndex: 3, rowIndex: row))
        .value =
        invoice.subtotal;
    row++;

    sheet
        .cell(xl.CellIndex.indexByColumnRow(columnIndex: 2, rowIndex: row))
        .value =
    'Tax (${invoice.taxPercent}%):';
    sheet
        .cell(xl.CellIndex.indexByColumnRow(columnIndex: 3, rowIndex: row))
        .value =
        invoice.taxAmount;
    row++;

    sheet
        .cell(xl.CellIndex.indexByColumnRow(columnIndex: 2, rowIndex: row))
        .value =
    'Discount${invoice.discountType == 'percent' ? ' (${invoice.discount}%)' : ''}:';
    sheet
        .cell(xl.CellIndex.indexByColumnRow(columnIndex: 3, rowIndex: row))
        .value =
        invoice.discountAmount;
    row++;

    sheet.cell(xl.CellIndex.indexByColumnRow(columnIndex: 2, rowIndex: row))
      ..value = 'TOTAL:'
      ..cellStyle = xl.CellStyle(bold: true, fontSize: 14);
    sheet.cell(xl.CellIndex.indexByColumnRow(columnIndex: 3, rowIndex: row))
      ..value = invoice.grandTotal
      ..cellStyle = xl.CellStyle(bold: true, fontSize: 14);

    // Save file
    final bytes = excel.encode();
    if (bytes != null) {
      final directory = await getApplicationDocumentsDirectory();
      final file = File('${directory.path}/${invoice.invoiceNumber}.xlsx');
      await file.writeAsBytes(bytes);

      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Excel saved to: ${file.path}'),
            duration: const Duration(seconds: 5),
          ),
        );
      }
    }
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Error exporting Excel: $e')));
    }
  }
}

// ============================================================================
// MAIN HOME PAGE
// ============================================================================

class InvoiceHomePage extends StatefulWidget {
  const InvoiceHomePage({Key? key}) : super(key: key);

  @override
  State<InvoiceHomePage> createState() => _InvoiceHomePageState();
}

class _InvoiceHomePageState extends State<InvoiceHomePage> {
  int _selectedIndex = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Invoice Generator'), elevation: 2),
      body: _selectedIndex == 0
          ? const InvoiceFormPage()
          : const SavedInvoicesPage(),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedIndex,
        backgroundColor: Colors.white,
        indicatorColor: Colors.green.shade100,
        onDestinationSelected: (index) {
          setState(() {
            _selectedIndex = index;
          });
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.create),
            selectedIcon: Icon(Icons.create, color: Colors.green),
            label: 'Create Invoice',
          ),
          NavigationDestination(
            icon: Icon(Icons.folder),
            selectedIcon: Icon(Icons.folder, color: Colors.green),
            label: 'Saved Invoices',
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// INVOICE FORM PAGE
// ============================================================================

class InvoiceFormPage extends StatefulWidget {
  final Invoice? editInvoice;

  const InvoiceFormPage({Key? key, this.editInvoice}) : super(key: key);

  @override
  State<InvoiceFormPage> createState() => _InvoiceFormPageState();
}

class _InvoiceFormPageState extends State<InvoiceFormPage> {
  final _formKey = GlobalKey<FormState>();
  final uuid = const Uuid();

  // Form fields
  String _invoiceType = 'Company';
  final List<String> _invoiceTypes = ['Company', 'Business', 'Other'];

  final _companyNameController = TextEditingController(); // NEW
  final _senderNameController = TextEditingController();
  final _senderAddressController = TextEditingController();
  final _senderContactController = TextEditingController();

  final _recipientNameController = TextEditingController();
  final _recipientAddressController = TextEditingController();
  final _recipientContactController = TextEditingController();

  String _invoiceNumber = '';
  DateTime _invoiceDate = DateTime.now();
  DateTime _dueDate = DateTime.now().add(const Duration(days: 30));

  List<InvoiceItem> _items = [];

  final _taxController = TextEditingController(text: '0');
  final _discountController = TextEditingController(text: '0');
  String _discountType = 'fixed';
  final _currencyController = TextEditingController(text: 'USD');

  String? _editingInvoiceId;

  @override
  void initState() {
    super.initState();
    _invoiceNumber = generateInvoiceNumber();

    if (widget.editInvoice != null) {
      _loadInvoiceForEditing(widget.editInvoice!);
    } else {
      _items.add(InvoiceItem(description: '', quantity: 1, unitPrice: 0.0));
    }
  }

  void _loadInvoiceForEditing(Invoice invoice) {
    _editingInvoiceId = invoice.id;
    _invoiceType = invoice.type;
    _companyNameController.text = invoice.companyName;
    _senderNameController.text = invoice.senderName;
    _senderAddressController.text = invoice.senderAddress;
    _senderContactController.text = invoice.senderContact;
    _recipientNameController.text = invoice.recipientName;
    _recipientAddressController.text = invoice.recipientAddress;
    _recipientContactController.text = invoice.recipientContact;
    _invoiceNumber = invoice.invoiceNumber;
    _invoiceDate = invoice.date;
    _dueDate = invoice.dueDate;
    _items = List.from(invoice.items);
    _taxController.text = invoice.taxPercent.toString();
    _discountController.text = invoice.discount.toString();
    _discountType = invoice.discountType;
    _currencyController.text = invoice.currency;
  }

  double get _subtotal => _items.fold(0.0, (sum, item) => sum + item.lineTotal);

  double get _taxAmount {
    final taxPercent = double.tryParse(_taxController.text) ?? 0.0;
    return _subtotal * (taxPercent / 100);
  }

  double get _discountAmount {
    final discount = double.tryParse(_discountController.text) ?? 0.0;
    if (_discountType == 'percent') {
      return _subtotal * (discount / 100);
    }
    return discount;
  }

  double get _grandTotal => _subtotal + _taxAmount - _discountAmount;

  Future<void> _saveInvoice() async {
    if (!_formKey.currentState!.validate()) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please fix validation errors')),
      );
      return;
    }

    if (_items.isEmpty || _items.every((item) => item.description.isEmpty)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please add at least one item')),
      );
      return;
    }

    final invoice = Invoice(
      id: _editingInvoiceId ?? uuid.v4(),
      type: _invoiceType,
      companyName: _companyNameController.text,
      senderName: _senderNameController.text,
      senderAddress: _senderAddressController.text,
      senderContact: _senderContactController.text,
      recipientName: _recipientNameController.text,
      recipientAddress: _recipientAddressController.text,
      recipientContact: _recipientContactController.text,
      invoiceNumber: _invoiceNumber,
      date: _invoiceDate,
      dueDate: _dueDate,
      items: _items.where((item) => item.description.isNotEmpty).toList(),
      taxPercent: double.tryParse(_taxController.text) ?? 0.0,
      discount: double.tryParse(_discountController.text) ?? 0.0,
      discountType: _discountType,
      currency: _currencyController.text,
      createdAt: DateTime.now(),
    );

    final invoices = await loadInvoicesFromPrefs();

    if (_editingInvoiceId != null) {
      final index = invoices.indexWhere((inv) => inv.id == _editingInvoiceId);
      if (index != -1) {
        invoices[index] = invoice;
      }
    } else {
      invoices.add(invoice);
    }

    final success = await saveInvoicesToPrefs(invoices);

    if (mounted) {
      if (success) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Invoice saved successfully!')),
        );
        _clearForm();
      } else {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Failed to save invoice')));
      }
    }
  }

  void _clearForm() {
    setState(() {
      _editingInvoiceId = null;
      _invoiceType = 'Company';
      _companyNameController.clear();
      _senderNameController.clear();
      _senderAddressController.clear();
      _senderContactController.clear();
      _recipientNameController.clear();
      _recipientAddressController.clear();
      _recipientContactController.clear();
      _invoiceNumber = generateInvoiceNumber();
      _invoiceDate = DateTime.now();
      _dueDate = DateTime.now().add(const Duration(days: 30));
      _items = [InvoiceItem(description: '', quantity: 1, unitPrice: 0.0)];
      _taxController.text = '0';
      _discountController.text = '0';
      _discountType = 'fixed';
      _currencyController.text = 'USD';
    });
  }

  Future<void> _selectDate(BuildContext context, bool isInvoiceDate) async {
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: isInvoiceDate ? _invoiceDate : _dueDate,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
      builder: (context, child) {
        return Theme(
          data: ThemeData.light().copyWith(
            colorScheme: const ColorScheme.light(primary: Colors.green),
          ),
          child: child!,
        );
      },
    );

    if (picked != null) {
      setState(() {
        if (isInvoiceDate) {
          _invoiceDate = picked;
        } else {
          _dueDate = picked;
        }
      });
    }
  }

  void _addItem() {
    setState(() {
      _items.add(InvoiceItem(description: '', quantity: 1, unitPrice: 0.0));
    });
  }

  void _removeItem(int index) {
    if (_items.length > 1) {
      setState(() {
        _items.removeAt(index);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final currencyFormat = NumberFormat.currency(symbol: '\$');

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16.0),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Invoice Type Selection
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Invoice Type',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: Colors.green,
                      ),
                    ),
                    const SizedBox(height: 8),
                    DropdownButtonFormField<String>(
                      value: _invoiceType,
                      decoration: const InputDecoration(
                        border: OutlineInputBorder(),
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                      ),
                      items: _invoiceTypes.map((type) {
                        return DropdownMenuItem(value: type, child: Text(type));
                      }).toList(),
                      onChanged: (value) {
                        setState(() {
                          _invoiceType = value!;
                        });
                      },
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Sender Info
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'From (Sender)',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: Colors.green,
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextFormField(
                      controller: _companyNameController,
                      decoration: const InputDecoration(
                        labelText: 'Company Name',
                        hintText: 'e.g. GreenTech Solutions',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextFormField(
                      controller: _senderNameController,
                      decoration: const InputDecoration(
                        labelText: 'Contact Person *',
                        hintText: 'Your name',
                        border: OutlineInputBorder(),
                      ),
                      validator: (value) =>
                      value?.isEmpty ?? true ? 'Required' : null,
                    ),
                    const SizedBox(height: 8),
                    TextFormField(
                      controller: _senderAddressController,
                      decoration: const InputDecoration(
                        labelText: 'Address *',
                        hintText: 'Street, City, State, ZIP',
                        border: OutlineInputBorder(),
                      ),
                      maxLines: 2,
                      validator: (value) =>
                      value?.isEmpty ?? true ? 'Required' : null,
                    ),
                    const SizedBox(height: 8),
                    TextFormField(
                      controller: _senderContactController,
                      decoration: const InputDecoration(
                        labelText: 'Contact *',
                        hintText: 'Phone / Email',
                        border: OutlineInputBorder(),
                      ),
                      validator: (value) =>
                      value?.isEmpty ?? true ? 'Required' : null,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Recipient Info
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'To (Recipient)',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: Colors.green,
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextFormField(
                      controller: _recipientNameController,
                      decoration: const InputDecoration(
                        labelText: 'Name *',
                        hintText: 'Client name',
                        border: OutlineInputBorder(),
                      ),
                      validator: (value) =>
                      value?.isEmpty ?? true ? 'Required' : null,
                    ),
                    const SizedBox(height: 8),
                    TextFormField(
                      controller: _recipientAddressController,
                      decoration: const InputDecoration(
                        labelText: 'Address *',
                        hintText: 'Street, City, State, ZIP',
                        border: OutlineInputBorder(),
                      ),
                      maxLines: 2,
                      validator: (value) =>
                      value?.isEmpty ?? true ? 'Required' : null,
                    ),
                    const SizedBox(height: 8),
                    TextFormField(
                      controller: _recipientContactController,
                      decoration: const InputDecoration(
                        labelText: 'Contact *',
                        hintText: 'Phone / Email',
                        border: OutlineInputBorder(),
                      ),
                      validator: (value) =>
                      value?.isEmpty ?? true ? 'Required' : null,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Invoice Metadata
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Invoice Details',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: Colors.green,
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextFormField(
                      initialValue: _invoiceNumber,
                      decoration: const InputDecoration(
                        labelText: 'Invoice Number',
                        border: OutlineInputBorder(),
                      ),
                      readOnly: true,
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: ListTile(
                            title: const Text('Invoice Date'),
                            subtitle: Text(
                              DateFormat('MMM dd, yyyy').format(_invoiceDate),
                            ),
                            trailing: const Icon(
                              Icons.calendar_today,
                              color: Colors.green,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                              side: BorderSide(color: Colors.green.shade300),
                            ),
                            onTap: () => _selectDate(context, true),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: ListTile(
                            title: const Text('Due Date'),
                            subtitle: Text(
                              DateFormat('MMM dd, yyyy').format(_dueDate),
                            ),
                            trailing: const Icon(
                              Icons.calendar_today,
                              color: Colors.green,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                              side: BorderSide(color: Colors.green.shade300),
                            ),
                            onTap: () => _selectDate(context, false),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Line Items
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Items',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: Colors.green,
                          ),
                        ),
                        ElevatedButton.icon(
                          onPressed: _addItem,
                          icon: const Icon(Icons.add, color: Colors.white),
                          label: const Text('Add Item'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    ..._items.asMap().entries.map((entry) {
                      final index = entry.key;
                      final item = entry.value;
                      return _buildItemRow(index, item, currencyFormat);
                    }).toList(),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Totals
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Summary',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: Colors.green,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: _taxController,
                            decoration: const InputDecoration(
                              labelText: 'Tax (%)',
                              border: OutlineInputBorder(),
                            ),
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            inputFormatters: [
                              FilteringTextInputFormatter.allow(
                                RegExp(r'^\d+\.?\d{0,2}'),
                              ),
                            ],
                            onChanged: (_) => setState(() {}),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextFormField(
                            controller: _discountController,
                            decoration: InputDecoration(
                              labelText:
                              'Discount (${_discountType == 'fixed' ? '\$' : '%'})',
                              border: const OutlineInputBorder(),
                            ),
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            inputFormatters: [
                              FilteringTextInputFormatter.allow(
                                RegExp(r'^\d+\.?\d{0,2}'),
                              ),
                            ],
                            onChanged: (_) => setState(() {}),
                          ),
                        ),
                        const SizedBox(width: 8),
                        DropdownButton<String>(
                          value: _discountType,
                          items: const [
                            DropdownMenuItem(value: 'fixed', child: Text('\$')),
                            DropdownMenuItem(
                              value: 'percent',
                              child: Text('%'),
                            ),
                          ],
                          onChanged: (value) {
                            setState(() {
                              _discountType = value!;
                            });
                          },
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    _buildSummaryRow(
                      'Subtotal:',
                      currencyFormat.format(_subtotal),
                    ),
                    _buildSummaryRow('Tax:', currencyFormat.format(_taxAmount)),
                    _buildSummaryRow(
                      'Discount:',
                      currencyFormat.format(_discountAmount),
                    ),
                    const Divider(thickness: 2, color: Colors.green),
                    _buildSummaryRow(
                      'TOTAL:',
                      currencyFormat.format(_grandTotal),
                      isBold: true,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 24),

            // Action Buttons
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: _saveInvoice,
                    icon: const Icon(Icons.save),
                    label: const Text('Save Invoice'),
                    style: ElevatedButton.styleFrom(
                      padding: const EdgeInsets.all(16),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _clearForm,
                    icon: const Icon(Icons.clear),
                    label: const Text('Clear'),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.all(16),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }

  Widget _buildItemRow(
      int index,
      InvoiceItem item,
      NumberFormat currencyFormat,
      ) {
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.all(12.0),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  flex: 3,
                  child: TextFormField(
                    initialValue: item.description,
                    decoration: const InputDecoration(
                      labelText: 'Description',
                      border: OutlineInputBorder(),
                      contentPadding: EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 8,
                      ),
                    ),
                    onChanged: (value) {
                      setState(() {
                        item.description = value;
                      });
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextFormField(
                    initialValue: item.quantity.toString(),
                    decoration: const InputDecoration(
                      labelText: 'Qty',
                      border: OutlineInputBorder(),
                      contentPadding: EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 8,
                      ),
                    ),
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    onChanged: (value) {
                      setState(() {
                        item.quantity = int.tryParse(value) ?? 1;
                        if (item.quantity < 1) item.quantity = 1;
                      });
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 2,
                  child: TextFormField(
                    initialValue: item.unitPrice.toString(),
                    decoration: const InputDecoration(
                      labelText: 'Price',
                      border: OutlineInputBorder(),
                      contentPadding: EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 8,
                      ),
                    ),
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(
                        RegExp(r'^\d+\.?\d{0,2}'),
                      ),
                    ],
                    onChanged: (value) {
                      setState(() {
                        item.unitPrice = double.tryParse(value) ?? 0.0;
                      });
                    },
                  ),
                ),
                const SizedBox(width: 8),
                IconButton(
                  icon: const Icon(Icons.delete, color: Colors.red),
                  onPressed: () => _removeItem(index),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: Text(
                'Line Total: ${currencyFormat.format(item.lineTotal)}',
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                  color: Colors.green,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSummaryRow(String label, String value, {bool isBold = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4.0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: isBold ? 18 : 16,
              fontWeight: isBold ? FontWeight.bold : FontWeight.normal,
              color: isBold ? Colors.green.shade700 : null,
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontSize: isBold ? 18 : 16,
              fontWeight: isBold ? FontWeight.bold : FontWeight.normal,
              color: isBold ? Colors.green.shade700 : null,
            ),
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _companyNameController.dispose();
    _senderNameController.dispose();
    _senderAddressController.dispose();
    _senderContactController.dispose();
    _recipientNameController.dispose();
    _recipientAddressController.dispose();
    _recipientContactController.dispose();
    _taxController.dispose();
    _discountController.dispose();
    _currencyController.dispose();
    super.dispose();
  }
}

// ============================================================================
// SAVED INVOICES PAGE
// ============================================================================

class SavedInvoicesPage extends StatefulWidget {
  const SavedInvoicesPage({Key? key}) : super(key: key);

  @override
  State<SavedInvoicesPage> createState() => _SavedInvoicesPageState();
}

class _SavedInvoicesPageState extends State<SavedInvoicesPage> {
  List<Invoice> _invoices = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadInvoices();
  }

  Future<void> _loadInvoices() async {
    setState(() {
      _isLoading = true;
    });

    final invoices = await loadInvoicesFromPrefs();

    setState(() {
      _invoices = invoices;
      _isLoading = false;
    });
  }

  Future<void> _deleteInvoice(String id) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete Invoice'),
        content: const Text('Are you sure you want to delete this invoice?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );

    if (confirm == true) {
      final success = await deleteInvoice(id);
      if (mounted) {
        if (success) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(const SnackBar(content: Text('Invoice deleted')));
          _loadInvoices();
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Failed to delete invoice')),
          );
        }
      }
    }
  }

  void _loadInvoiceForEditing(Invoice invoice) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => Scaffold(
          appBar: AppBar(title: const Text('Edit Invoice')),
          body: InvoiceFormPage(editInvoice: invoice),
        ),
      ),
    ).then((_) => _loadInvoices());
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Center(
        child: CircularProgressIndicator(color: Colors.green),
      );
    }

    if (_invoices.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.inbox, size: 64, color: Colors.green.shade400),
            const SizedBox(height: 16),
            Text(
              'No saved invoices',
              style: TextStyle(fontSize: 18, color: Colors.green.shade600),
            ),
          ],
        ),
      );
    }

    final currencyFormat = NumberFormat.currency(symbol: '\$');
    final dateFormat = DateFormat('MMM dd, yyyy');

    return RefreshIndicator(
      onRefresh: _loadInvoices,
      color: Colors.green,
      child: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: _invoices.length,
        itemBuilder: (context, index) {
          final invoice = _invoices[index];
          return Card(
            margin: const EdgeInsets.only(bottom: 12),
            child: ExpansionTile(
              title: Text(
                invoice.invoiceNumber,
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  color: Colors.green,
                ),
              ),
              subtitle: Text(
                '${invoice.recipientName} • ${currencyFormat.format(invoice.grandTotal)}',
              ),
              trailing: Chip(
                label: Text(invoice.type),
                backgroundColor: Colors.green.shade100,
              ),
              children: [
                Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildDetailRow('Date:', dateFormat.format(invoice.date)),
                      _buildDetailRow(
                        'Due Date:',
                        dateFormat.format(invoice.dueDate),
                      ),
                      if (invoice.companyName.isNotEmpty)
                        _buildDetailRow('Company:', invoice.companyName),
                      _buildDetailRow('From:', invoice.senderName),
                      _buildDetailRow('To:', invoice.recipientName),
                      _buildDetailRow(
                        'Items:',
                        '${invoice.items.length} item(s)',
                      ),
                      _buildDetailRow(
                        'Subtotal:',
                        currencyFormat.format(invoice.subtotal),
                      ),
                      _buildDetailRow(
                        'Tax:',
                        currencyFormat.format(invoice.taxAmount),
                      ),
                      _buildDetailRow(
                        'Discount:',
                        currencyFormat.format(invoice.discountAmount),
                      ),
                      const Divider(color: Colors.green),
                      _buildDetailRow(
                        'TOTAL:',
                        currencyFormat.format(invoice.grandTotal),
                        isBold: true,
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Expanded(
                            child: ElevatedButton.icon(
                              onPressed: () => _loadInvoiceForEditing(invoice),
                              icon: const Icon(Icons.edit),
                              label: const Text('Edit'),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: ElevatedButton.icon(
                              onPressed: () => exportToPdf(context, invoice),
                              icon: const Icon(Icons.picture_as_pdf),
                              label: const Text('PDF'),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.green.shade700,
                                foregroundColor: Colors.white,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: ElevatedButton.icon(
                              onPressed: () => exportToExcel(context, invoice),
                              icon: const Icon(Icons.table_chart),
                              label: const Text('Excel'),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.green.shade600,
                                foregroundColor: Colors.white,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          IconButton(
                            onPressed: () => _deleteInvoice(invoice.id),
                            icon: const Icon(Icons.delete, color: Colors.red),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildDetailRow(String label, String value, {bool isBold = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4.0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: TextStyle(
              fontWeight: isBold ? FontWeight.bold : FontWeight.normal,
              fontSize: isBold ? 16 : 14,
              color: isBold ? Colors.green.shade700 : null,
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontWeight: isBold ? FontWeight.bold : FontWeight.normal,
              fontSize: isBold ? 16 : 14,
              color: isBold ? Colors.green.shade700 : null,
            ),
          ),
        ],
      ),
    );
  }
}
