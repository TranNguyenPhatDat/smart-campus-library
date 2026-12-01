import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../models/borrow_model.dart';

class MyBorrowsScreen extends StatefulWidget {
  final bool isAdmin;

  const MyBorrowsScreen({super.key, required this.isAdmin});

  @override
  State<MyBorrowsScreen> createState() => _MyBorrowsScreenState();
}

class _MyBorrowsScreenState extends State<MyBorrowsScreen> {
  final DateFormat _dateFormat = DateFormat('dd/MM/yyyy HH:mm');
  final NumberFormat _currencyFormat = NumberFormat.currency(locale: 'vi_VN', symbol: 'đ', decimalDigits: 0);

  String _statusFilter = 'Tất cả';
  final Set<String> _processingIds = {};

  static const _brownDeep = Color(0xFF3E2723);
  static const _brownDark = Color(0xFF3E2723);
  static const _brownMain = Color(0xFF5D4037);
  static const _brownSoft = Color(0xFFEFEBE9);
  static const _borderBrown = Color(0xFFE8DCD5);
  static const _textDark = Color(0xFF3E2723);
  static const _textMuted = Color(0xFF795548);

  bool _isReturned(String status) {
    final s = status.trim().toLowerCase();
    return s == 'đã trả' || s == 'returned';
  }

  bool _isPendingReturn(String status) {
    final s = status.trim().toLowerCase();
    return s == 'chờ xác nhận trả' || s == 'pending_return';
  }

  String _formatMoney(int amount) {
    return _currencyFormat.format(amount);
  }

  // Admin cập nhật Trạng Thái Đơn Hàng (Đã tiếp nhận / Đã bàn giao DVVC / Đã giao / Đã trả)
  Future<void> _updateOrderStatus(BorrowRecord record, String newOrderStatus) async {
    try {
      await FirebaseFirestore.instance.collection('borrows').doc(record.id).update({
        'orderStatus': newOrderStatus,
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Đã cập nhật đơn hàng thành "$newOrderStatus"'),
            backgroundColor: _brownMain,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Không thể cập nhật đơn hàng: $e'), backgroundColor: Colors.red.shade700),
        );
      }
    }
  }

  // Sinh viên gửi yêu cầu trả sách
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
            content: Text('Đã gửi yêu cầu trả "${record.bookTitle}". Vui lòng mang sách tới quầy hoặc đưa mã QR để Thủ thư xác nhận.'),
            backgroundColor: _brownMain,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Không thể gửi yêu cầu trả sách: $e'), backgroundColor: Colors.red.shade700),
        );
      }
    } finally {
      if (mounted) setState(() => _processingIds.remove(record.id));
    }
  }

  // Admin xác nhận đã nhận lại sách -> Cập nhật status & orderStatus thành "Đã trả"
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
        'orderStatus': 'Đã trả',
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
            backgroundColor: _brownDeep,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Lỗi xác nhận trả sách: $e'), backgroundColor: Colors.red.shade700),
        );
      }
    } finally {
      if (mounted) setState(() => _processingIds.remove(record.id));
    }
  }

  // HỘP THOẠI THANH TOÁN CHI TIẾT
  void _showPaymentDialog(BorrowRecord record) {
    String selectedMethod = 'Chuyển khoản QR';
    final overdueDays = record.calculateOverdueDays();
    final lateFee = record.calculateLateFee();
    final totalAmount = record.calculateTotalAmount();

    const bankId = 'MB';
    const accountNo = '0023411535';
    const accountName = 'TRAN NGUYEN PHAT DAT';
    final transferContent = 'MINIBOOK ${record.studentId}';

    final vietQrImageUrl = 'https://img.vietqr.io/image/$bankId-$accountNo-compact2.png?amount=$totalAmount&addInfo=${Uri.encodeComponent(transferContent)}&accountName=${Uri.encodeComponent(accountName)}';
    final vietQrDeepLink = 'https://vietqr.me/$bankId/$accountNo/$totalAmount/${Uri.encodeComponent(transferContent)}';
    final momoDeepLink = 'https://nhantien.momo.vn/$accountNo/$totalAmount';

    showDialog(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final isMomo = selectedMethod == 'Ví MoMo';
          final isVietQr = selectedMethod == 'Chuyển khoản QR';
          final isCash = selectedMethod == 'Tiền mặt tại quầy';

          final currentDeepLink = isMomo ? momoDeepLink : vietQrDeepLink;

          return AlertDialog(
            backgroundColor: Colors.white,
            surfaceTintColor: Colors.transparent,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            title: const Row(
              children: [
                Icon(Icons.payment_rounded, color: _brownMain),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Hóa Đơn Thanh Toán Thuê Sách',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: _textDark),
                  ),
                ),
              ],
            ),
            content: SingleChildScrollView(
              child: SizedBox(
                width: 440,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFAF8F5),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: _borderBrown),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                  color: _brownSoft,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: const Icon(Icons.menu_book_rounded, color: _brownMain, size: 24),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      record.bookTitle,
                                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: _textDark),
                                    ),
                                    Text(
                                      'Độc giả: ${record.studentName} (${record.studentId})',
                                      style: const TextStyle(fontSize: 12, color: _textMuted),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const Divider(height: 20, color: _borderBrown),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text('Số ngày thuê:', style: TextStyle(fontSize: 13, color: _textMuted)),
                              Text('${record.rentalDays} ngày', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: _textDark)),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text('Giá thuê / ngày:', style: TextStyle(fontSize: 13, color: _textMuted)),
                              Text('${_formatMoney(record.pricePerDay)}/ngày', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: _textDark)),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text('Tiền mượn gốc:', style: TextStyle(fontSize: 13, color: _textMuted)),
                              Text(_formatMoney(record.totalRentalFee), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: _brownMain)),
                            ],
                          ),
                          if (overdueDays > 0) ...[
                            const SizedBox(height: 4),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text('Phạt trễ hạn ($overdueDays ngày):', style: const TextStyle(fontSize: 13, color: Colors.redAccent, fontWeight: FontWeight.w600)),
                                Text('+${_formatMoney(lateFee)}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Colors.redAccent)),
                              ],
                            ),
                          ],
                          const Divider(height: 20, color: _borderBrown),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text('TỔNG CẦN THANH TOÁN:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: _textDark)),
                              Text(
                                _formatMoney(totalAmount),
                                style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 18, color: _brownMain),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Text('Chọn phương thức thanh toán:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: _textDark)),
                    const SizedBox(height: 6),
                    Container(
                      decoration: BoxDecoration(
                        border: Border.all(color: _borderBrown),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Column(
                        children: [
                          RadioListTile<String>(
                            value: 'Chuyển khoản QR',
                            groupValue: selectedMethod,
                            activeColor: _brownMain,
                            contentPadding: const EdgeInsets.symmetric(horizontal: 10),
                            title: const Row(
                              children: [
                                Icon(Icons.qr_code_scanner_rounded, color: Color(0xFF0284C7), size: 20),
                                SizedBox(width: 8),
                                Text('Chuyển Khoản Ngân Hàng (VietQR Thật)', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                              ],
                            ),
                            onChanged: (val) => setDialogState(() => selectedMethod = val!),
                          ),
                          const Divider(height: 1, indent: 12, endIndent: 12),
                          RadioListTile<String>(
                            value: 'Ví MoMo',
                            groupValue: selectedMethod,
                            activeColor: _brownMain,
                            contentPadding: const EdgeInsets.symmetric(horizontal: 10),
                            title: const Row(
                              children: [
                                Icon(Icons.account_balance_wallet_rounded, color: Color(0xFFA50064), size: 20),
                                SizedBox(width: 8),
                                Text('Ví Điện Tử MoMo (Quét Mở App)', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                              ],
                            ),
                            onChanged: (val) => setDialogState(() => selectedMethod = val!),
                          ),
                          const Divider(height: 1, indent: 12, endIndent: 12),
                          RadioListTile<String>(
                            value: 'Tiền mặt tại quầy',
                            groupValue: selectedMethod,
                            activeColor: _brownMain,
                            contentPadding: const EdgeInsets.symmetric(horizontal: 10),
                            title: const Row(
                              children: [
                                Icon(Icons.payments_rounded, color: Color(0xFF2E7D32), size: 20),
                                SizedBox(width: 8),
                                Text('Tiền Mặt tại Quầy Thư Viện', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                              ],
                            ),
                            onChanged: (val) => setDialogState(() => selectedMethod = val!),
                          ),
                        ],
                      ),
                    ),

                    if (!isCash) ...[
                      const SizedBox(height: 14),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFAF8F5),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: _borderBrown),
                        ),
                        child: Column(
                          children: [
                            if (isVietQr)
                              ClipRRect(
                                borderRadius: BorderRadius.circular(8),
                                child: Image.network(
                                  vietQrImageUrl,
                                  height: 220,
                                  fit: BoxFit.contain,
                                  loadingBuilder: (_, child, progress) => progress == null
                                      ? child
                                      : const SizedBox(height: 180, child: Center(child: CircularProgressIndicator(color: _brownMain))),
                                  errorBuilder: (_, __, ___) => QrImageView(
                                    data: vietQrDeepLink,
                                    size: 160,
                                  ),
                                ),
                              )
                            else
                              QrImageView(
                                data: currentDeepLink,
                                version: QrVersions.auto,
                                size: 160,
                                backgroundColor: Colors.white,
                                eyeStyle: const QrEyeStyle(eyeShape: QrEyeShape.square, color: _brownDeep),
                                dataModuleStyle: const QrDataModuleStyle(dataModuleShape: QrDataModuleShape.square, color: _textDark),
                              ),
                            const SizedBox(height: 10),
                            Text(
                              '📱 Quét mã QR bằng Camera điện thoại, App Ngân hàng hoặc MoMo để tự động mở App và điền ${_formatMoney(totalAmount)}!',
                              textAlign: TextAlign.center,
                              style: const TextStyle(fontSize: 11.5, color: _textMuted, fontWeight: FontWeight.w600),
                            ),
                            const SizedBox(height: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(color: _borderBrown),
                              ),
                              child: Text(
                                'Ngân hàng: MB Bank  •  STK: $accountNo\nTên: $accountName\nNội dung: $transferContent',
                                textAlign: TextAlign.center,
                                style: const TextStyle(fontSize: 11, color: _textDark, height: 1.3),
                              ),
                            ),
                          ],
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
              FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: const Color(0xFF2E7D32)),
                onPressed: () async {
                  await FirebaseFirestore.instance.collection('borrows').doc(record.id).update({
                    'isPaid': true,
                    'paymentMethod': selectedMethod,
                    'paidAt': FieldValue.serverTimestamp(),
                  });

                  if (mounted) {
                    Navigator.pop(dialogContext);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('Đã xác nhận thanh toán ${_formatMoney(totalAmount)} thành công!'),
                        backgroundColor: const Color(0xFF2E7D32),
                      ),
                    );
                  }
                },
                icon: const Icon(Icons.check_circle_outline_rounded, size: 18),
                label: const Text('Xác nhận đã thanh toán'),
              ),
            ],
          );
        },
      ),
    );
  }

  // Admin tùy chỉnh Phí phạt trễ hạn
  void _showAdminEditFeeDialog(BorrowRecord record) {
    final lateFeeController = TextEditingController(text: record.lateFeePerDay.toString());

    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Tùy Chỉnh Phí Phạt Trễ Hạn (Admin)'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Sách: ${record.bookTitle}', style: const TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 12),
            TextField(
              controller: lateFeeController,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Phí phạt trễ hạn 1 ngày (VNĐ)',
                suffixText: 'đ/ngày',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Hủy'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: _brownMain),
            onPressed: () async {
              final newFee = int.tryParse(lateFeeController.text.trim()) ?? record.lateFeePerDay;
              await FirebaseFirestore.instance.collection('borrows').doc(record.id).update({
                'lateFeePerDay': newFee,
              });

              if (mounted) {
                Navigator.pop(dialogContext);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('Đã cập nhật mức phạt trễ hạn: ${_formatMoney(newFee)}/ngày')),
                );
              }
            },
            child: const Text('Cập nhật'),
          ),
        ],
      ),
    );
  }

  void _showQrModal(BorrowRecord record) {
    final payload = 'MINIBOOK|BORROW_ID:${record.id}|BOOK:${record.bookId}|MSSV:${record.studentId}|STATUS:${record.status}';

    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Row(
          children: [
            Icon(Icons.qr_code_2_rounded, color: _brownMain),
            SizedBox(width: 8),
            Expanded(
              child: Text(
                'Mã QR Phiếu Mượn / Trả Sách',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: _textDark),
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
                color: const Color(0xFFFAF8F5),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: _borderBrown),
              ),
              child: QrImageView(
                data: payload,
                version: QrVersions.auto,
                size: 190,
                backgroundColor: Colors.white,
                eyeStyle: const QrEyeStyle(eyeShape: QrEyeShape.square, color: _brownDeep),
                dataModuleStyle: const QrDataModuleStyle(dataModuleShape: QrDataModuleShape.square, color: _textDark),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              record.bookTitle,
              textAlign: TextAlign.center,
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: _textDark),
            ),
            const SizedBox(height: 4),
            Text(
              'Độc giả: ${record.studentName} (${record.studentId})',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 12.5, color: _textMuted),
            ),
            const SizedBox(height: 4),
            Text(
              'Trạng thái: ${record.status}',
              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: _brownMain),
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
              style: FilledButton.styleFrom(backgroundColor: _brownMain),
              icon: const Icon(Icons.task_alt_rounded, size: 18),
              label: const Text('Xác nhận đã trả'),
            ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Đóng', style: TextStyle(color: _textMuted)),
          ),
        ],
      ),
    );
  }

  Widget _buildStatusBadge(String status) {
    final returned = _isReturned(status);
    final pending = _isPendingReturn(status);

    Color bgColor = _brownSoft;
    Color textColor = _brownMain;
    IconData icon = Icons.menu_book_rounded;

    if (returned) {
      bgColor = const Color(0xFFE8F5E9);
      textColor = const Color(0xFF2E7D32);
      icon = Icons.check_circle_rounded;
    } else if (pending) {
      bgColor = const Color(0xFFFFF3E0);
      textColor = const Color(0xFFE65100);
      icon = Icons.hourglass_top_rounded;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: bgColor, borderRadius: BorderRadius.circular(16)),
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

    final overdueDays = record.calculateOverdueDays();
    final lateFee = record.calculateLateFee();
    final totalAmount = record.calculateTotalAmount();

    final receiverName = record.receiverName.isEmpty ? record.studentName : record.receiverName;
    final receiverPhone = record.receiverPhone.isEmpty ? 'Chưa có SĐT' : record.receiverPhone;
    final deliveryAddr = record.deliveryAddress.isEmpty ? 'Nhận trực tiếp tại quầy' : record.deliveryAddress;

    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: _borderBrown),
      ),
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
                    color: _brownSoft,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.menu_book_rounded, color: _brownMain, size: 22),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        record.bookTitle,
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15.5, color: _textDark),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Độc giả: ${record.studentName}  •  MSSV: ${record.studentId}',
                        style: const TextStyle(fontSize: 12.5, color: _textMuted),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                _buildStatusBadge(record.status),
              ],
            ),
            const SizedBox(height: 10),

            // KHUNG THÔNG TIN GIAO HÀNG & ĐƠN HÀNG
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFFF5F0EB),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: _brownMain,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              record.orderCode,
                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 11.5),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text('$receiverName ($receiverPhone)', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: _textDark)),
                        ],
                      ),
                      Row(
                        children: [
                          if (record.hasComplaint || record.complaintStatus.isNotEmpty) ...[
                            _buildComplaintStatusBadge(record.complaintStatus),
                            const SizedBox(width: 6),
                          ],
                          _buildOrderStatusBadge(record.orderStatus),
                        ],
                      ),
                    ],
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
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          const Text('Tổng tiền: ', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: _textDark)),
                          Text(_formatMoney(totalAmount), style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: _brownMain)),
                        ],
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: record.isPaid ? const Color(0xFFE8F5E9) : const Color(0xFFFFEBEE),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: record.isPaid ? const Color(0xFFA5D6A7) : const Color(0xFFEF9A9A)),
                        ),
                        child: Text(
                          record.isPaid ? '✓ Đã thanh toán (${record.paymentMethod})' : '✕ Chưa thanh toán',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: record.isPaid ? const Color(0xFF2E7D32) : const Color(0xFFC62828),
                          ),
                        ),
                      ),
                    ],
                  ),

                  if (overdueDays > 0 && !returned) ...[
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFEBEE),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: Colors.redAccent.shade100),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.warning_amber_rounded, color: Colors.redAccent, size: 16),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              'Trễ hạn $overdueDays ngày! Phạt: +${_formatMoney(lateFee)} (Mức phạt: ${_formatMoney(record.lateFeePerDay)}/ngày)',
                              style: const TextStyle(color: Colors.redAccent, fontSize: 11.5, fontWeight: FontWeight.bold),
                            ),
                          ),
                          if (widget.isAdmin)
                            InkWell(
                              onTap: () => _showAdminEditFeeDialog(record),
                              child: const Text('Sửa phạt', style: TextStyle(color: _brownMain, fontSize: 11, decoration: TextDecoration.underline)),
                            ),
                        ],
                      ),
                    ),
                  ],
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
                          SizedBox(width: 4),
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
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.amber.shade900,
                      side: BorderSide(color: Colors.amber.shade300),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                    onPressed: () => _showUserComplaintDialog(record),
                    icon: const Icon(Icons.report_problem_outlined, size: 16),
                    label: const Text('Khiếu nại đơn thuê', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold)),
                  ),
                  const SizedBox(width: 8),
                ],

                if (!widget.isAdmin && !record.isPaid)
                  FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: const Color(0xFF2E7D32)),
                    onPressed: () => _showPaymentDialog(record),
                    icon: const Icon(Icons.payment_rounded, size: 16),
                    label: const Text('Thanh Toán', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold)),
                  ),

                if (!widget.isAdmin && !record.isPaid) const SizedBox(width: 8),

                if (widget.isAdmin && !returned)
                  FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: _brownMain),
                    onPressed: isBusy ? null : () => _confirmReturnBook(record),
                    icon: isBusy
                        ? const SizedBox(width: 15, height: 15, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                        : const Icon(Icons.check_circle_outline_rounded, size: 17),
                    label: Text(
                      isBusy ? 'Đang xử lý...' : 'Xác nhận đã trả',
                      style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                    ),
                  )
                else if (!widget.isAdmin && !returned && !pending)
                  FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: _brownMain),
                    onPressed: isBusy ? null : () => _requestReturnBook(record),
                    icon: isBusy
                        ? const SizedBox(width: 15, height: 15, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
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
                      color: const Color(0xFFFFF3E0),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Text(
                      'Chờ Thủ thư xác nhận',
                      style: TextStyle(color: Color(0xFFE65100), fontSize: 12, fontWeight: FontWeight.w600),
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
      backgroundColor: const Color(0xFFFAF8F5),
      appBar: AppBar(
        backgroundColor: _brownMain,
        foregroundColor: Colors.white,
        elevation: 0,
        title: Text(
          widget.isAdmin ? 'Quản Lý Mượn Trả & Đơn Hàng Vận Chuyển (Admin)' : 'Đơn Hàng Giao & Phiếu Mượn Của Tôi',
          style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.bold),
        ),
        actions: [
          if (widget.isAdmin)
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.amber.shade900,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                ),
                onPressed: () => _showAdminComplaintsDialog(),
                icon: const Icon(Icons.gavel_rounded, size: 16),
                label: const Text('Quản lý khiếu nại', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
              ),
            ),
        ],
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
                      selectedColor: _brownMain,
                      backgroundColor: _brownSoft,
                      labelStyle: TextStyle(
                        color: selected ? Colors.white : _textDark,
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
                  return const Center(child: CircularProgressIndicator(color: _brownMain));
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

                filtered.sort((a, b) {
                  final byDate = b.borrowDate.compareTo(a.borrowDate);
                  if (byDate != 0) return byDate;
                  return b.id.compareTo(a.id);
                });

                if (filtered.isEmpty) {
                  return const Center(
                    child: Text(
                      'Không có đơn hàng hoặc phiếu mượn nào.',
                      style: TextStyle(color: _textMuted),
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
  const brownMain = Color(0xFF5D4037);
  const textDark = Color(0xFF3E2723);
  const textMuted = Color(0xFF795548);
  const creamBg = Color(0xFFFAF8F5);
  const borderBrown = Color(0xFFE8DCD5);
  const brownDark = Color(0xFF3E2723);

  Widget buildComplaintStatusBadge(String status) {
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

  showDialog(
    context: context,
    builder: (dialogContext) => AlertDialog(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: const Row(
        children: [
          Icon(Icons.gavel_rounded, color: brownMain),
          SizedBox(width: 8),
          Text(
            '⚠️ Quản Lý Khiếu Nại Đơn Thuê (Admin)',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: textDark),
          ),
        ],
      ),
      content: SizedBox(
        width: 720,
        height: 540,
        child: StreamBuilder<QuerySnapshot>(
          stream: FirebaseFirestore.instance
              .collection('complaints')
              .orderBy('createdAt', descending: true)
              .snapshots(),
          builder: (ctx, snapshot) {
            if (snapshot.hasError) {
              return Center(child: Text('Lỗi tải dữ liệu khiếu nại: ${snapshot.error}'));
            }
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator(color: brownMain));
            }

            final docs = snapshot.data!.docs;
            if (docs.isEmpty) {
              return const Center(
                child: Text('Hiện chưa có đơn khiếu nại nào từ khách hàng.', style: TextStyle(color: textMuted)),
              );
            }

            final complaints = docs
                .map((doc) => ComplaintRecord.fromMap(doc.data() as Map<String, dynamic>, doc.id))
                .toList();

            return ListView.builder(
              itemCount: complaints.length,
              itemBuilder: (ctx, index) {
                final complaint = complaints[index];

                return Card(
                  margin: const EdgeInsets.symmetric(vertical: 6),
                  color: creamBg,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: const BorderSide(color: borderBrown),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: brownMain,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                'Mã đơn: ${complaint.orderCode}',
                                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12.5),
                              ),
                            ),
                            buildComplaintStatusBadge(complaint.status),
                          ],
                        ),
                        const SizedBox(height: 10),

                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('👤 Khách hàng: ${complaint.userName}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5, color: textDark)),
                                  const SizedBox(height: 4),
                                  Text('📞 SĐT liên hệ: ${complaint.userPhone.isNotEmpty ? complaint.userPhone : 'Chưa có SĐT'}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: brownMain)),
                                  const SizedBox(height: 4),
                                  Text('📚 Sách thuê: ${complaint.bookTitle} (Số lượng: ${complaint.bookQuantity})', style: const TextStyle(fontSize: 13, color: textDark)),
                                  const SizedBox(height: 4),
                                  Text('🏷️ Phân loại khiếu nại: ${complaint.category}', style: const TextStyle(fontSize: 12.5, color: brownDark, fontWeight: FontWeight.w600)),
                                  const SizedBox(height: 6),
                                  Container(
                                    width: double.infinity,
                                    padding: const EdgeInsets.all(8),
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      borderRadius: BorderRadius.circular(6),
                                      border: Border.all(color: borderBrown),
                                    ),
                                    child: Text(
                                      '💬 Nội dung: "${complaint.description}"',
                                      style: const TextStyle(fontSize: 12.5, color: textDark, fontStyle: FontStyle.italic),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (complaint.imageUrl.isNotEmpty) ...[
                              const SizedBox(width: 12),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(8),
                                child: Container(
                                  width: 80,
                                  height: 90,
                                  color: Colors.white,
                                  child: complaint.imageUrl.startsWith('data:image')
                                      ? Image.memory(base64Decode(complaint.imageUrl.split(',').last), fit: BoxFit.cover)
                                      : Image.network(complaint.imageUrl, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const Icon(Icons.broken_image)),
                                ),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 12),

                        Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            const Text('Phương án giải quyết: ', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5, color: textDark)),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: brownMain),
                              ),
                              child: DropdownButtonHideUnderline(
                                child: DropdownButton<String>(
                                  value: complaint.status,
                                  style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: textDark),
                                  items: const [
                                    DropdownMenuItem(value: 'Đã tiếp nhận', child: Text('📦 Đã tiếp nhận')),
                                    DropdownMenuItem(value: 'Đang xử lý', child: Text('⏳ Đang xử lý')),
                                    DropdownMenuItem(value: 'Đã xử lý', child: Text('✅ Đã xử lý')),
                                    DropdownMenuItem(value: 'Từ chối xử lý', child: Text('❌ Từ chối xử lý')),
                                  ],
                                  onChanged: (newStatus) async {
                                    if (newStatus == null || newStatus == complaint.status) return;

                                    try {
                                      await FirebaseFirestore.instance
                                          .collection('complaints')
                                          .doc(complaint.id)
                                          .update({'status': newStatus});

                                      if (complaint.orderId.isNotEmpty) {
                                        await FirebaseFirestore.instance
                                            .collection('borrows')
                                            .doc(complaint.orderId)
                                            .update({
                                          'hasComplaint': true,
                                          'complaintStatus': newStatus,
                                        });
                                      }

                                      ScaffoldMessenger.of(context).showSnackBar(
                                        SnackBar(
                                          content: Text('Đã chuyển trạng thái khiếu nại thành "$newStatus"!'),
                                          backgroundColor: Colors.green,
                                        ),
                                      );
                                    } catch (e) {
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        SnackBar(content: Text('Lỗi cập nhật: $e'), backgroundColor: Colors.redAccent),
                                      );
                                    }
                                  },
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              },
            );
          },
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext),
          child: const Text('Đóng', style: TextStyle(color: textMuted)),
        ),
      ],
    ),
  );
}
