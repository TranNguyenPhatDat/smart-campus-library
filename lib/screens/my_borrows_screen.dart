import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:intl/intl.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:image_picker/image_picker.dart';
import '../models/borrow_model.dart';
import 'complaint_management_screen.dart';

class MyBorrowsScreen extends StatefulWidget {
  final bool isAdmin;

  const MyBorrowsScreen({super.key, required this.isAdmin});

  @override
  State<MyBorrowsScreen> createState() => _MyBorrowsScreenState();
}

class _MyBorrowsScreenState extends State<MyBorrowsScreen> {
  final DateFormat _dateFormat = DateFormat('dd/MM/yyyy HH:mm');
  String _statusFilter = 'Tất cả';
  final Set<String> _processingIds = {};

  static const _brownEspresso = Color(0xFF4A2C1D);
  static const _brownWood = Color(0xFF6F452B);
  static const _brownCaramel = Color(0xFF8C5A3C);
  static const _brownCream = Color(0xFFF6EFE9);
  static const _brownBorder = Color(0xFFE6D7C8);
  static const _pageBg = Color(0xFFFAF7F4);
  static const _inkDark = Color(0xFF2B1A12);
  static const _inkMuted = Color(0xFF7A6355);

  static const _brownMain = Color(0xFF6F452B);
  static const _brownDark = Color(0xFF4A2C1D);
  static const _brownSoft = Color(0xFFF6EFE9);
  static const _borderBrown = Color(0xFFE6D7C8);
  static const _textDark = Color(0xFF2B1A12);
  static const _textMuted = Color(0xFF7A6355);

  String _formatMoney(num amount) {
    return NumberFormat.currency(locale: 'vi_VN', symbol: 'đ', decimalDigits: 0).format(amount);
  }

  Future<void> _updateOrderStatus(BorrowRecord record, String newStatus) async {
    try {
      await FirebaseFirestore.instance.collection('borrows').doc(record.id).update({
        'orderStatus': newStatus,
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Đã cập nhật trạng thái đơn hàng thành "$newStatus"!'),
            backgroundColor: _brownWood,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Lỗi cập nhật trạng thái: $e'), backgroundColor: Colors.red.shade700),
        );
      }
    }
  }

  bool _isReturned(String status) {
    final s = status.trim().toLowerCase();
    return s == 'đã trả' || s == 'returned';
  }

  bool _isPendingReturn(String status) {
    final s = status.trim().toLowerCase();
    return s == 'chờ xác nhận trả' || s == 'pending_return';
  }

  // Người dùng (Sinh viên) gửi yêu cầu trả sách
  Future<void> _requestReturnBook(BorrowRecord record) async {
    if (_processingIds.contains(record.id)) return;
    setState(() => _processingIds.add(record.id));

    try {
      await FirebaseFirestore.instance.collection('borrows').doc(record.id).update({
        'status': 'Chờ xác nhận trả',
        'returnRequestedAt': FieldValue.serverTimestamp(),
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Đã gửi yêu cầu trả "${record.bookTitle}". Vui lòng mang sách tới quầy hoặc đưa mã QR để Thủ thư xác nhận.',
            ),
            backgroundColor: _brownWood,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Không thể gửi yêu cầu trả sách: $e'),
            backgroundColor: Colors.red.shade700,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _processingIds.remove(record.id));
    }
  }

  // Admin (Thủ thư) xác nhận đã nhận lại sách và cộng +1 tồn kho
  Future<void> _confirmReturnBook(BorrowRecord record) async {
    if (!widget.isAdmin || _processingIds.contains(record.id)) return;
    setState(() => _processingIds.add(record.id));

    try {
      final firestore = FirebaseFirestore.instance;
      final borrowRef = firestore.collection('borrows').doc(record.id);
      final latestSnap = await borrowRef.get();
      final latestStatus = (latestSnap.data()?['status'] ?? record.status).toString();

      if (_isReturned(latestStatus)) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Phiếu mượn này đã được xác nhận trả trước đó.')),
          );
        }
        return;
      }

      final batch = firestore.batch();
      batch.update(borrowRef, {
        'status': 'Đã trả',
        'returnedDate': FieldValue.serverTimestamp(),
        'confirmedBy': FirebaseAuth.instance.currentUser?.email ?? 'admin',
      });

      if (record.bookId.isNotEmpty) {
        final bookRef = firestore.collection('books').doc(record.bookId);
        batch.set(
          bookRef,
          {'availableCopies': FieldValue.increment(1)},
          SetOptions(merge: true),
        );
      }

      await batch.commit();

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Đã xác nhận trả "${record.bookTitle}" cho ${record.studentName} (+1 kho).'),
            backgroundColor: _brownEspresso,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Lỗi xác nhận trả sách: $e'),
            backgroundColor: Colors.red.shade700,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _processingIds.remove(record.id));
    }
  }

  void _showQrModal(BorrowRecord record) {
    final payload =
        'SMART_LIBRARY|BORROW_ID:${record.id}|BOOK:${record.bookId}|MSSV:${record.studentId}|STATUS:${record.status}';

    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Row(
          children: [
            Icon(Icons.qr_code_2_rounded, color: _brownWood),
            SizedBox(width: 8),
            Expanded(
              child: Text(
                'Mã QR Phiếu Mượn / Trả Sách',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: _inkDark),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: _brownCream,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: _brownBorder),
              ),
              child: QrImageView(
                data: payload,
                version: QrVersions.auto,
                size: 190,
                backgroundColor: Colors.white,
                eyeStyle: const QrEyeStyle(eyeShape: QrEyeShape.square, color: _brownEspresso),
                dataModuleStyle: const QrDataModuleStyle(dataModuleShape: QrDataModuleShape.square, color: _inkDark),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              record.bookTitle,
              textAlign: TextAlign.center,
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: _inkDark),
            ),
            const SizedBox(height: 4),
            Text(
              'Độc giả: ${record.studentName} (${record.studentId})',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 12.5, color: _inkMuted),
            ),
            const SizedBox(height: 4),
            Text(
              'Trạng thái: ${record.status}',
              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: _brownWood),
            ),
          ],
        ),
        actions: [
          if (widget.isAdmin && !_isReturned(record.status))
            FilledButton.icon(
              onPressed: () {
                Navigator.pop(dialogContext);
                _confirmReturnBook(record);
              },
              icon: const Icon(Icons.task_alt_rounded, size: 18),
              label: const Text('Xác nhận đã trả'),
            ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Đóng', style: TextStyle(color: _inkMuted)),
          ),
        ],
      ),
    );
  }

  void _showPaymentModal(BorrowRecord record) {
    try {
      final currencyFormat = NumberFormat.currency(locale: 'vi_VN', symbol: 'đ', decimalDigits: 0);
      num totalAmount = 0;
      try {
        totalAmount = record.calculateTotalAmount();
      } catch (_) {
        totalAmount = record.totalRentalFee > 0 ? record.totalRentalFee : 35000;
      }

      final qrData = 'MINIBOOK_PAY|ORDER:${record.id}|AMT:$totalAmount|CODE:${record.orderCode}';

      showDialog(
        context: context,
        builder: (dialogContext) => AlertDialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          title: const Row(
            children: [
              Icon(Icons.payments_rounded, color: Colors.green),
              SizedBox(width: 8),
              Text('Thanh Toán Đơn Thuê', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Sách: ${record.bookTitle}', style: const TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              Text('Mã đơn: ${record.orderCode}', style: const TextStyle(fontSize: 12.5, color: Colors.grey)),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.green.shade50,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.green.shade200),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('Tổng tiền thanh toán:', style: TextStyle(fontWeight: FontWeight.w600)),
                    Text(
                      currencyFormat.format(totalAmount),
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Colors.green.shade800),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              const Text('Quét mã QR chuyển khoản:', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  border: Border.all(color: Colors.grey.shade300),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: SizedBox(
                  width: 150,
                  height: 150,
                  child: QrImageView(
                    data: qrData,
                    version: QrVersions.auto,
                    size: 150,
                    backgroundColor: Colors.white,
                  ),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Đóng', style: TextStyle(color: Colors.grey)),
            ),
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: Colors.green),
              onPressed: () async {
                try {
                  await FirebaseFirestore.instance.collection('borrows').doc(record.id).update({
                    'isPaid': true,
                    'paymentMethod': 'Chuyển khoản QR',
                    'paidAt': FieldValue.serverTimestamp(),
                  });
                  if (dialogContext.mounted) Navigator.pop(dialogContext);
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Thanh toán thành công!'), backgroundColor: Colors.green),
                    );
                  }
                } catch (e) {
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Lỗi thanh toán: $e'), backgroundColor: Colors.red),
                    );
                  }
                }
              },
              icon: const Icon(Icons.check_circle_rounded, size: 18),
              label: const Text('Xác nhận đã thanh toán'),
            ),
          ],
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Lỗi mở khung thanh toán: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  Widget _buildSafeImage(String imageStr, {double? height, double? width, BoxFit fit = BoxFit.cover}) {
    if (imageStr.isEmpty) {
      return Container(
        height: height ?? 100,
        width: width ?? double.infinity,
        color: Colors.grey.shade100,
        alignment: Alignment.center,
        child: const Icon(Icons.image_not_supported_outlined, size: 30, color: Colors.grey),
      );
    }
    try {
      if (imageStr.startsWith('data:image')) {
        final parts = imageStr.split(',');
        if (parts.length > 1) {
          final bytes = base64Decode(parts.last.trim());
          return Image.memory(
            bytes,
            height: height,
            width: width,
            fit: fit,
            errorBuilder: (_, __, ___) => Container(
              height: height ?? 100,
              width: width ?? double.infinity,
              color: Colors.grey.shade100,
              alignment: Alignment.center,
              child: const Icon(Icons.broken_image_rounded, size: 30, color: Colors.grey),
            ),
          );
        }
      } else if (imageStr.startsWith('http://') || imageStr.startsWith('https://')) {
        return Image.network(
          imageStr,
          height: height,
          width: width,
          fit: fit,
          errorBuilder: (_, __, ___) => Container(
            height: height ?? 100,
            width: width ?? double.infinity,
            color: Colors.grey.shade100,
            alignment: Alignment.center,
            child: const Icon(Icons.broken_image_rounded, size: 30, color: Colors.grey),
          ),
        );
      } else {
        final bytes = base64Decode(imageStr.trim());
        return Image.memory(
          bytes,
          height: height,
          width: width,
          fit: fit,
          errorBuilder: (_, __, ___) => Container(
            height: height ?? 100,
            width: width ?? double.infinity,
            color: Colors.grey.shade100,
            alignment: Alignment.center,
            child: const Icon(Icons.broken_image_rounded, size: 30, color: Colors.grey),
          ),
        );
      }
    } catch (_) {
      return Container(
        height: height ?? 100,
        width: width ?? double.infinity,
        color: Colors.grey.shade100,
        alignment: Alignment.center,
        child: const Icon(Icons.broken_image_rounded, size: 30, color: Colors.grey),
      );
    }
    return Container(
      height: height ?? 100,
      width: width ?? double.infinity,
      color: Colors.grey.shade100,
      alignment: Alignment.center,
      child: const Icon(Icons.broken_image_rounded, size: 30, color: Colors.grey),
    );
  }

  void _showUserSurchargeModal(BorrowRecord record) {
    try {
      final currencyFormat = NumberFormat.currency(locale: 'vi_VN', symbol: 'đ', decimalDigits: 0);

      showDialog(
        context: context,
        builder: (dialogContext) => AlertDialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Row(
            children: [
              const Icon(Icons.build_circle_rounded, color: Colors.deepOrange, size: 26),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Thông Tin Phụ Thu (${record.orderCode})',
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16.5, color: _inkDark),
                ),
              ),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Sách: ${record.bookTitle}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5, color: _inkDark)),
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFF3E0),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFFFFB74D)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Lý do phụ thu: ${record.surchargeReason}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: _inkDark)),
                      const SizedBox(height: 6),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text('Phí phụ thu:', style: TextStyle(fontSize: 13, color: _inkDark)),
                          Text(
                            currencyFormat.format(record.surchargeAmount),
                            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Colors.amber.shade900),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                if (record.surchargeImage.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  const Text('Ảnh bằng chứng từ Admin:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: _inkDark)),
                  const SizedBox(height: 6),
                  GestureDetector(
                    onTap: () {
                      showDialog(
                        context: context,
                        builder: (_) => Dialog(
                          backgroundColor: Colors.transparent,
                          child: InteractiveViewer(
                            child: _buildSafeImage(record.surchargeImage, fit: BoxFit.contain),
                          ),
                        ),
                      );
                    },
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: _buildSafeImage(record.surchargeImage, height: 120, width: double.infinity, fit: BoxFit.cover),
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                if (record.surchargePaid)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    decoration: BoxDecoration(
                      color: Colors.green.shade50,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: Colors.green),
                    ),
                    child: const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.check_circle_rounded, color: Colors.green, size: 20),
                        SizedBox(width: 8),
                        Text('Đã thanh toán phụ thu', style: TextStyle(color: Colors.green, fontWeight: FontWeight.bold, fontSize: 13.5)),
                      ],
                    ),
                  )
                else ...[
                  const Text('Quét QR thanh toán phụ thu:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: _inkDark)),
                  const SizedBox(height: 8),
                  Center(
                    child: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        border: Border.all(color: Colors.grey.shade300),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: SizedBox(
                        width: 140,
                        height: 140,
                        child: QrImageView(
                          data: 'MINIBOOK_SURCHARGE_PAY|ORDER:${record.id}|AMT:${record.surchargeAmount}',
                          version: QrVersions.auto,
                          size: 140,
                          backgroundColor: Colors.white,
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Đóng', style: TextStyle(color: Colors.grey)),
            ),
            if (!record.surchargePaid)
              FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: Colors.deepOrange.shade800),
                onPressed: () async {
                  try {
                    await FirebaseFirestore.instance.collection('borrows').doc(record.id).update({
                      'surchargePaid': true,
                      'surchargePaidAt': FieldValue.serverTimestamp(),
                    });
                    if (dialogContext.mounted) Navigator.pop(dialogContext);
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Thanh toán phụ thu thành công!'), backgroundColor: Colors.green),
                      );
                    }
                  } catch (e) {
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Lỗi thanh toán phụ thu: $e'), backgroundColor: Colors.red),
                      );
                    }
                  }
                },
                icon: const Icon(Icons.check_circle_rounded, size: 18),
                label: const Text('Thanh toán phụ thu'),
              ),
          ],
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Lỗi mở thông tin phụ thu: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  void _showComplaintModal(BorrowRecord record) {
    final complaintController = TextEditingController(text: record.complaintDescription);
    String selectedCategory = record.complaintCategory.isNotEmpty
        ? record.complaintCategory
        : '📖 Sách hư / Hỏng bìa / Rách trang';
    String imageBase64 = record.complaintImage;
    bool isUploadingImage = false;

    final categories = [
      '📖 Sách hư / Hỏng bìa / Rách trang',
      '📦 Giao sai sách / Thiếu sách',
      '❓ Khác',
    ];

    showDialog(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (ctx, setModalState) => Dialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.warning_rounded, color: Colors.amber, size: 26),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Khiếu Nại Đơn Thuê (${record.orderCode})',
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: _inkDark),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF3EFEA),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Mã đơn hàng: ${record.orderCode}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: _inkDark)),
                          const SizedBox(height: 4),
                          Text('Sách thuê: ${record.bookTitle}', style: const TextStyle(fontSize: 13, color: _inkMuted)),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Text('Phân loại khiếu nại *', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5, color: _inkDark)),
                    const SizedBox(height: 8),
                    DropdownButtonFormField<String>(
                      value: categories.contains(selectedCategory) ? selectedCategory : categories.first,
                      decoration: InputDecoration(
                        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: _brownEspresso)),
                        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: _brownEspresso, width: 1.5)),
                      ),
                      items: categories.map((cat) => DropdownMenuItem(value: cat, child: Text(cat, style: const TextStyle(fontSize: 13.5)))).toList(),
                      onChanged: (val) {
                        if (val != null) setModalState(() => selectedCategory = val);
                      },
                    ),
                    const SizedBox(height: 16),
                    const Text('Mô tả khiếu nại *', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5, color: _inkDark)),
                    const SizedBox(height: 8),
                    TextField(
                      controller: complaintController,
                      maxLines: 3,
                      style: const TextStyle(fontSize: 13.5),
                      decoration: InputDecoration(
                        hintText: 'Nhập chi tiết vấn đề bạn gặp phải với đơn thuê này...',
                        hintStyle: TextStyle(color: Colors.grey.shade400, fontSize: 13),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: Colors.grey.shade300)),
                        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: _brownEspresso, width: 1.5)),
                        contentPadding: const EdgeInsets.all(12),
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Text('Hình ảnh minh chứng (tùy chọn)', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5, color: _inkDark)),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                            side: BorderSide(color: Colors.grey.shade300),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                          onPressed: isUploadingImage
                              ? null
                              : () async {
                                  try {
                                    setModalState(() => isUploadingImage = true);
                                    final picker = ImagePicker();
                                    final XFile? image = await picker.pickImage(source: ImageSource.gallery, imageQuality: 70);
                                    if (image != null) {
                                      final bytes = await image.readAsBytes();
                                      final base64Str = base64Encode(bytes);
                                      setModalState(() {
                                        imageBase64 = 'data:image/png;base64,$base64Str';
                                      });
                                    }
                                  } catch (e) {
                                    if (mounted) {
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        SnackBar(content: Text('Không thể chọn ảnh: $e')),
                                      );
                                    }
                                  } finally {
                                    setModalState(() => isUploadingImage = false);
                                  }
                                },
                          icon: const Icon(Icons.photo_camera_outlined, size: 18, color: _inkDark),
                          label: Text(
                            imageBase64.isNotEmpty ? 'Đã tải ảnh (Đổi ảnh)' : 'Tải ảnh chụp sản phẩm lên',
                            style: const TextStyle(color: _inkDark, fontSize: 13),
                          ),
                        ),
                        if (imageBase64.isNotEmpty) ...[
                          const SizedBox(width: 12),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: imageBase64.startsWith('data:image')
                                ? Image.memory(
                                    base64Decode(imageBase64.split(',').last),
                                    width: 44,
                                    height: 44,
                                    fit: BoxFit.cover,
                                  )
                                : Image.network(
                                    imageBase64,
                                    width: 44,
                                    height: 44,
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, __, ___) => const Icon(Icons.broken_image, size: 30),
                                  ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 24),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        TextButton(
                          onPressed: () => Navigator.pop(dialogContext),
                          child: const Text('Hủy', style: TextStyle(color: _inkMuted, fontSize: 14)),
                        ),
                        const SizedBox(width: 12),
                        ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF4A2C1D),
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                          onPressed: () async {
                            final desc = complaintController.text.trim();
                            if (desc.isEmpty) {
                              ScaffoldMessenger.of(ctx).showSnackBar(
                                const SnackBar(content: Text('Vui lòng nhập mô tả khiếu nại!')),
                              );
                              return;
                            }

                            try {
                              await FirebaseFirestore.instance.collection('borrows').doc(record.id).update({
                                'hasComplaint': true,
                                'complaintCategory': selectedCategory,
                                'complaintDescription': desc,
                                'complaintImage': imageBase64,
                                'complaintStatus': 'Đã tiếp nhận',
                              });

                              if (dialogContext.mounted) Navigator.pop(dialogContext);
                              if (mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text('Đã gửi đơn khiếu nại thành công! Admin sẽ phản hồi sớm.'),
                                    backgroundColor: _brownWood,
                                  ),
                                );
                              }
                            } catch (e) {
                              if (mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(content: Text('Lỗi gửi khiếu nại: $e'), backgroundColor: Colors.red),
                                );
                              }
                            }
                          },
                          child: const Text('Gửi Khiếu Nại', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStatusBadge(String status) {
    final returned = _isReturned(status);
    final pending = _isPendingReturn(status);

    Color bgColor = _brownCream;
    Color textColor = _brownEspresso;
    IconData icon = Icons.menu_book_rounded;

    if (returned) {
      bgColor = const Color(0xFFEDE2D6);
      textColor = _brownWood;
      icon = Icons.check_circle_rounded;
    } else if (pending) {
      bgColor = const Color(0xFFFEF3C7);
      textColor = const Color(0xFFB45309);
      icon = Icons.hourglass_top_rounded;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: bgColor, borderRadius: BorderRadius.circular(20)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: textColor),
          const SizedBox(width: 5),
          Text(
            status.isEmpty ? 'Đang mượn' : status,
            style: TextStyle(color: textColor, fontSize: 11.5, fontWeight: FontWeight.bold),
          ),
        ],
      ),
    );
  }

  // Thẻ Trạng Thái Đơn Hàng (Đã tiếp nhận / Đã bàn giao ĐVVC / Đã giao / Đã trả)
  Widget _buildOrderStatusBadge(String orderStatus) {
    Color bgColor = const Color(0xFFFFF3E0);
    Color textColor = const Color(0xFFE65100);
    IconData icon = Icons.local_shipping_outlined;

    if (orderStatus == 'Đã bàn giao DVVC' || orderStatus.contains('bàn giao')) {
      bgColor = const Color(0xFFE0F2FE);
      textColor = const Color(0xFF0284C7);
      icon = Icons.local_shipping_rounded;
    } else if (orderStatus == 'Đã giao' || orderStatus.contains('Đã giao')) {
      bgColor = const Color(0xFFE8F5E9);
      textColor = const Color(0xFF2E7D32);
      icon = Icons.mark_chat_read_rounded;
    } else if (orderStatus == 'Đã trả') {
      bgColor = const Color(0xFFEFEBE9);
      textColor = _brownMain;
      icon = Icons.check_circle_outline_rounded;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(color: bgColor, borderRadius: BorderRadius.circular(14)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: textColor),
          const SizedBox(width: 4),
          Text(
            orderStatus,
            style: TextStyle(color: textColor, fontSize: 11, fontWeight: FontWeight.bold),
          ),
        ],
      ),
    );
  }

  // Thẻ Trạng Thái Khiếu Nại (Đã tiếp nhận / Đang xử lý / Đã xử lý / Từ chối xử lý)
  Widget _buildComplaintStatusBadge(String status) {
    Color bgColor = const Color(0xFFFFF3E0);
    Color textColor = const Color(0xFFE65100);
    IconData icon = Icons.info_outline;

    if (status == 'Đang xử lý') {
      bgColor = const Color(0xFFE0F2FE);
      textColor = const Color(0xFF0284C7);
      icon = Icons.hourglass_top_rounded;
    } else if (status == 'Đã xử lý') {
      bgColor = const Color(0xFFE8F5E9);
      textColor = const Color(0xFF2E7D32);
      icon = Icons.check_circle_rounded;
    } else if (status == 'Từ chối xử lý') {
      bgColor = const Color(0xFFFFEBEE);
      textColor = const Color(0xFFC62828);
      icon = Icons.cancel_outlined;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: textColor.withValues(alpha: 0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: textColor),
          const SizedBox(width: 4),
          Text(
            'Khiếu nại: $status',
            style: TextStyle(color: textColor, fontSize: 11, fontWeight: FontWeight.bold),
          ),
        ],
      ),
    );
  }

  // Hộp thoại Khiếu nại đơn thuê dành cho Người Dùng
  void _showUserComplaintDialog(BorrowRecord record) {
    String selectedCategory = 'Sách hư';
    final descController = TextEditingController();
    String imageBase64 = '';

    Future<void> pickComplaintImage(StateSetter setDialogState) async {
      try {
        final picker = ImagePicker();
        final XFile? file = await picker.pickImage(
          source: ImageSource.gallery,
          maxWidth: 600,
          imageQuality: 75,
        );
        if (file == null) return;

        final bytes = await file.readAsBytes();
        final base64String = 'data:image/jpeg;base64,${base64Encode(bytes)}';
        setDialogState(() {
          imageBase64 = base64String;
        });
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Lỗi chọn ảnh: $e'), backgroundColor: Colors.redAccent),
          );
        }
      }
    }

    showDialog(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Row(
            children: [
              const Icon(Icons.report_problem_rounded, color: Colors.amber),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Khiếu Nại Đơn Thuê (${record.orderCode})',
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16.5, color: _textDark),
                ),
              ),
            ],
          ),
          content: SingleChildScrollView(
            child: SizedBox(
              width: 460,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: _brownSoft,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Mã đơn hàng: ${record.orderCode}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: _brownDark)),
                        const SizedBox(height: 2),
                        Text('Sách thuê: ${record.bookTitle}', style: const TextStyle(fontSize: 12.5, color: _textDark)),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),

                  const Text('Phân loại khiếu nại *', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: _textDark)),
                  const SizedBox(height: 6),
                  DropdownButtonFormField<String>(
                    value: selectedCategory,
                    decoration: InputDecoration(
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    ),
                    items: const [
                      DropdownMenuItem(value: 'Sách hư', child: Text('📖 Sách hư / Hỏng bìa / Rách trang')),
                      DropdownMenuItem(value: 'Sai sách', child: Text('❌ Giao sai sách / Thiếu sách')),
                      DropdownMenuItem(value: 'Khác', child: Text('💬 Lý do khác')),
                    ],
                    onChanged: (val) {
                      if (val != null) {
                        setDialogState(() {
                          selectedCategory = val;
                        });
                      }
                    },
                  ),
                  const SizedBox(height: 14),

                  const Text('Mô tả khiếu nại *', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: _textDark)),
                  const SizedBox(height: 6),
                  TextField(
                    controller: descController,
                    maxLines: 3,
                    decoration: InputDecoration(
                      hintText: 'Nhập chi tiết vấn đề bạn gặp phải với đơn thuê này...',
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: const BorderSide(color: _brownMain, width: 1.5),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),

                  const Text('Hình ảnh minh chứng (tùy chọn)', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: _textDark)),
                  const SizedBox(height: 6),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: _brownDark,
                      side: const BorderSide(color: _borderBrown),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                    onPressed: () => pickComplaintImage(setDialogState),
                    icon: const Icon(Icons.add_a_photo_outlined, size: 18),
                    label: Text(imageBase64.isEmpty ? 'Tải ảnh chụp sản phẩm lên' : 'Thay đổi ảnh chụp'),
                  ),
                  if (imageBase64.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Container(
                      height: 100,
                      decoration: BoxDecoration(
                        border: Border.all(color: _borderBrown),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: Image.memory(
                        base64Decode(imageBase64.split(',').last),
                        fit: BoxFit.contain,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Hủy', style: TextStyle(color: _textMuted)),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: _brownMain,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              ),
              onPressed: () async {
                final desc = descController.text.trim();
                if (desc.isEmpty) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Vui lòng nhập văn bản mô tả khiếu nại!'), backgroundColor: Colors.orange),
                  );
                  return;
                }

                try {
                  final user = FirebaseAuth.instance.currentUser;
                  final complaintData = {
                    'orderId': record.id,
                    'orderCode': record.orderCode,
                    'userId': record.userId.isNotEmpty ? record.userId : (user?.uid ?? ''),
                    'userName': record.studentName.isNotEmpty ? record.studentName : 'Khách hàng',
                    'userPhone': record.receiverPhone.isNotEmpty ? record.receiverPhone : 'Chưa có SĐT',
                    'bookTitle': record.bookTitle,
                    'bookQuantity': 1,
                    'category': selectedCategory,
                    'description': desc,
                    'imageUrl': imageBase64,
                    'status': 'Đã tiếp nhận',
                    'createdAt': FieldValue.serverTimestamp(),
                  };

                  await FirebaseFirestore.instance.collection('complaints').add(complaintData);

                  await FirebaseFirestore.instance.collection('borrows').doc(record.id).update({
                    'hasComplaint': true,
                    'complaintStatus': 'Đã tiếp nhận',
                  });

                  if (mounted) {
                    Navigator.pop(dialogContext);
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Đã gửi khiếu nại thành công! Trạng thái mặc định: Đã tiếp nhận.'),
                        backgroundColor: Colors.green,
                      ),
                    );
                  }
                } catch (e) {
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Lỗi gửi khiếu nại: $e'), backgroundColor: Colors.redAccent),
                    );
                  }
                }
              },
              child: const Text('Gửi Khiếu Nại'),
            ),
          ],
        ),
      ),
    );
  }

  // Giao diện Quản Lý Khiếu Nại dành cho Admin
  void _showAdminComplaintsDialog() {
    showAdminComplaintsDialog(context);
  }

  Widget _buildBorrowCard(BorrowRecord record) {
    final returned = _isReturned(record.status);
    final pending = _isPendingReturn(record.status);
    final isBusy = _processingIds.contains(record.id);
    final deliveryAddr = record.deliveryAddress.isEmpty ? 'Nhận trực tiếp tại quầy' : record.deliveryAddress;

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(colors: [_brownWood, _brownCaramel]),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.auto_stories_rounded, color: Colors.white, size: 22),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        record.bookTitle,
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15.5, color: _inkDark),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Độc giả: ${record.studentName}  •  MSSV: ${record.studentId}',
                        style: const TextStyle(fontSize: 12.5, color: _inkMuted),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                _buildStatusBadge(record.status),
              ],
            ),
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(
                color: _brownCream,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: _brownBorder),
              ),
              child: Wrap(
                spacing: 16,
                runSpacing: 6,
                children: [
                  Text(
                    'Ngày mượn: ${_dateFormat.format(record.borrowDate)}',
                    style: const TextStyle(fontSize: 12, color: _inkDark),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    deliveryAddr == 'Nhận trực tiếp tại quầy'
                        ? '🏪 Nơi nhận: Nhận trực tiếp tại quầy'
                        : '📍 Địa chỉ giao tận nơi: $deliveryAddr',
                    style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w500, color: _textDark),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),

            // KHUNG CHI TIẾT THỜI GIAN & CHI PHÍ
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFFAF8F5),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: _borderBrown),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 16,
                    runSpacing: 6,
                    children: [
                      Text('Ngày mượn: ${_dateFormat.format(record.borrowDate)}', style: const TextStyle(fontSize: 12, color: _textDark)),
                      Text('Hạn trả: ${_dateFormat.format(record.dueDate)}', style: const TextStyle(fontSize: 12, color: _brownMain, fontWeight: FontWeight.w600)),
                      Text('Giá thuê: ${_formatMoney(record.pricePerDay)}/ngày (${record.rentalDays} ngày)', style: const TextStyle(fontSize: 12, color: _textMuted)),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                // ADMIN CẬP NHẬT TRẠNG THÁI ĐƠN HÀNG VẬN CHUYỂN
                if (widget.isAdmin && !returned) ...[
                  PopupMenuButton<String>(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: _brownSoft,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: _borderBrown),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.edit_road_rounded, size: 16, color: _brownDark),
                          const SizedBox(width: 4),
                          Text('Đổi trạng thái đơn', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: _brownDark)),
                          Icon(Icons.arrow_drop_down, size: 16, color: _brownDark),
                        ],
                      ),
                    ),
                    onSelected: (newStatus) => _updateOrderStatus(record, newStatus),
                    itemBuilder: (_) => const [
                      PopupMenuItem(value: 'Đã tiếp nhận', child: Text('📦 Đã tiếp nhận')),
                      PopupMenuItem(value: 'Đã bàn giao DVVC', child: Text('🚚 Đã bàn giao ĐVVC')),
                      PopupMenuItem(value: 'Đã giao', child: Text('✅ Đã giao hàng')),
                    ],
                  ),
                  const SizedBox(width: 8),
                ],

                // Nút Khiếu nại đơn thuê dành cho Người Dùng
                if (!widget.isAdmin) ...[
                  if (record.hasComplaint)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: Colors.amber.shade50,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.amber.shade300),
                      ),
                      child: Text(
                        'Đã khiếu nại (${record.complaintStatus.isEmpty ? 'Đã tiếp nhận' : record.complaintStatus})',
                        style: TextStyle(color: Colors.amber.shade900, fontSize: 12, fontWeight: FontWeight.bold),
                      ),
                    )
                  else
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.amber.shade900,
                        side: BorderSide(color: Colors.amber.shade700),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                      onPressed: () => _showComplaintModal(record),
                      icon: const Icon(Icons.report_problem_outlined, size: 16),
                      label: const Text('Khiếu nại đơn thuê', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                    ),
                  const SizedBox(width: 8),
                ],

                // Nút Xem Phụ Thu dành cho Người Dùng (Chỉ hiện khi Admin đã gắn phụ thu)
                if (!widget.isAdmin && record.hasSurcharge) ...[
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: record.surchargePaid ? Colors.green.shade800 : Colors.deepOrange.shade800,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                    onPressed: () => _showUserSurchargeModal(record),
                    icon: Icon(record.surchargePaid ? Icons.check_circle_outlined : Icons.report_problem_rounded, size: 16),
                    label: Text(
                      record.surchargePaid ? 'Phụ thu: Đã TT' : 'Xem Phụ Thu',
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                    ),
                  ),
                  const SizedBox(width: 8),
                ],

                if (!widget.isAdmin) ...[
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: _brownEspresso,
                      side: const BorderSide(color: _brownBorder),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                    onPressed: () => _showQrModal(record),
                    icon: const Icon(Icons.qr_code_rounded, size: 17),
                    label: const Text('Mã QR', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
                  ),
                  const SizedBox(width: 8),
                ],

                if (!widget.isAdmin) ...[
                  if (record.isPaid)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: Colors.green.shade50,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.green.shade300),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.check_circle_rounded, size: 14, color: Colors.green),
                          SizedBox(width: 4),
                          Text('Đã thanh toán', style: TextStyle(color: Colors.green, fontSize: 12, fontWeight: FontWeight.bold)),
                        ],
                      ),
                    )
                  else
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: Colors.green.shade700,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                      onPressed: () => _showPaymentModal(record),
                      icon: const Icon(Icons.payments_rounded, size: 16),
                      label: const Text('Thanh Toán', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                    ),
                  const SizedBox(width: 8),
                ],
                if (widget.isAdmin && !returned)
                  FilledButton.icon(
                    onPressed: isBusy ? null : () => _confirmReturnBook(record),
                    icon: isBusy
                        ? const SizedBox(
                      width: 15,
                      height: 15,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                        : const Icon(Icons.check_circle_outline_rounded, size: 17),
                    label: Text(
                      isBusy ? 'Đang xử lý...' : 'Xác nhận đã trả',
                      style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                    ),
                  )
                else if (!widget.isAdmin && !returned && !pending)
                  FilledButton.icon(
                    onPressed: isBusy ? null : () => _requestReturnBook(record),
                    icon: isBusy
                        ? const SizedBox(
                      width: 15,
                      height: 15,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                        : const Icon(Icons.assignment_return_rounded, size: 17),
                    label: Text(
                      isBusy ? 'Đang gửi...' : 'Trả sách',
                      style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                    ),
                  )
                else if (!widget.isAdmin && pending)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFEF3C7),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Text(
                        'Chờ Thủ thư xác nhận',
                        style: TextStyle(color: Color(0xFFB45309), fontSize: 12, fontWeight: FontWeight.w600),
                      ),
                    ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;
    final Query borrowsQuery = widget.isAdmin
        ? FirebaseFirestore.instance.collection('borrows')
        : FirebaseFirestore.instance.collection('borrows').where('userId', isEqualTo: user?.uid ?? '');

    final filters = ['Tất cả', 'Đang mượn', 'Chờ xác nhận trả', 'Đã trả'];

    return Scaffold(
      backgroundColor: _pageBg,
      appBar: AppBar(
        backgroundColor: _brownWood,
        foregroundColor: Colors.white,
        elevation: 0,
        title: Text(
          widget.isAdmin ? 'Quản Lý Mượn / Trả Sách (Admin)' : 'Phiếu Mượn & Trả Sách Của Tôi',
          style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.bold),
        ),
      ),
      body: Column(
        children: [
          Container(
            width: double.infinity,
            color: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: filters.map((f) {
                  final selected = _statusFilter == f;
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(f),
                      selected: selected,
                      showCheckmark: false,
                      selectedColor: _brownWood,
                      backgroundColor: _brownCream,
                      labelStyle: TextStyle(
                        color: selected ? Colors.white : _brownEspresso,
                        fontWeight: FontWeight.w600,
                        fontSize: 12.5,
                      ),
                      onSelected: (_) => setState(() => _statusFilter = f),
                    ),
                  );
                }).toList(),
              ),
            ),
          ),
          Expanded(
            child: StreamBuilder<QuerySnapshot>(
              stream: borrowsQuery.snapshots(),
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return Center(child: Text('Lỗi tải phiếu mượn: ${snapshot.error}'));
                }
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }

                final allRecords = snapshot.data!.docs
                    .map((doc) => BorrowRecord.fromMap(doc.data() as Map<String, dynamic>, doc.id))
                    .toList();

                final filtered = allRecords.where((r) {
                  if (_statusFilter == 'Tất cả') return true;
                  if (_statusFilter == 'Đã trả') return _isReturned(r.status);
                  if (_statusFilter == 'Chờ xác nhận trả') return _isPendingReturn(r.status);
                  return !_isReturned(r.status) && !_isPendingReturn(r.status);
                }).toList();

                // Sắp xếp phiếu mượn mới nhất lên đầu
                filtered.sort((a, b) {
                  final byDate = b.borrowDate.compareTo(a.borrowDate);
                  if (byDate != 0) return byDate;
                  return b.id.compareTo(a.id);
                });

                if (filtered.isEmpty) {
                  return const Center(
                    child: Text(
                      'Không có phiếu mượn nào trong mục này.',
                      style: TextStyle(color: _inkMuted),
                    ),
                  );
                }

                return Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 920),
                    child: ListView.builder(
                      padding: const EdgeInsets.all(16),
                      itemCount: filtered.length,
                      itemBuilder: (context, index) => _buildBorrowCard(filtered[index]),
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

// Top-level function để Admin mở trực tiếp hộp thoại Quản lý khiếu nại từ bất kỳ đâu
void showAdminComplaintsDialog(BuildContext context) {
  Navigator.push(
    context,
    MaterialPageRoute(builder: (_) => const ComplaintManagementScreen()),
  );
}
