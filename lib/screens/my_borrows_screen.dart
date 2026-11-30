import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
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

  Widget _buildBorrowCard(BorrowRecord record) {
    final returned = _isReturned(record.status);
    final pending = _isPendingReturn(record.status);
    final isBusy = _processingIds.contains(record.id);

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
                  Text(
                    'Hạn trả: ${_dateFormat.format(record.dueDate)}',
                    style: const TextStyle(fontSize: 12, color: _brownWood, fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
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
                const SizedBox(width: 10),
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