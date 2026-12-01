import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';
import '../models/borrow_model.dart';

class ComplaintManagementScreen extends StatefulWidget {
  const ComplaintManagementScreen({super.key});

  @override
  State<ComplaintManagementScreen> createState() => _ComplaintManagementScreenState();
}

class _ComplaintManagementScreenState extends State<ComplaintManagementScreen> {
  final DateFormat _dateFormat = DateFormat('dd/MM/yyyy HH:mm');
  String _statusFilter = 'Tất cả';

  static const _brownEspresso = Color(0xFF4A2C1D);
  static const _brownWood = Color(0xFF6F452B);
  static const _brownCream = Color(0xFFF6EFE9);
  static const _brownBorder = Color(0xFFE6D7C8);
  static const _pageBg = Color(0xFFFAF7F4);
  static const _inkDark = Color(0xFF2B1A12);
  static const _inkMuted = Color(0xFF7A6355);

  Future<void> _updateComplaintStatus(String borrowId, String newStatus) async {
    try {
      await FirebaseFirestore.instance.collection('borrows').doc(borrowId).update({
        'complaintStatus': newStatus,
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Đã cập nhật trạng thái xử lý khiếu nại thành "$newStatus"!'),
            backgroundColor: _brownWood,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Lỗi cập nhật: $e'), backgroundColor: Colors.red.shade700),
        );
      }
    }
  }

  void _showImagePreview(String imageStr) {
    showDialog(
      context: context,
      builder: (_) => Dialog(
        backgroundColor: Colors.transparent,
        child: Stack(
          alignment: Alignment.topRight,
          children: [
            InteractiveViewer(
              child: imageStr.startsWith('data:image')
                  ? Image.memory(base64Decode(imageStr.split(',').last), fit: BoxFit.contain)
                  : Image.network(imageStr, fit: BoxFit.contain),
            ),
            IconButton(
              onPressed: () => Navigator.pop(context),
              icon: const Icon(Icons.close_rounded, color: Colors.white, size: 28),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final Query complaintsQuery = FirebaseFirestore.instance
        .collection('borrows')
        .where('hasComplaint', isEqualTo: true);

    final filters = ['Tất cả', 'Đã tiếp nhận', 'Đang xử lý', 'Đã xử lý', 'Từ chối xử lý'];

    return Scaffold(
      backgroundColor: _pageBg,
      appBar: AppBar(
        backgroundColor: _brownWood,
        foregroundColor: Colors.white,
        elevation: 0,
        title: const Text(
          'Quản Lý Khiếu Nại Đơn Thuê (Admin)',
          style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.bold),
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
              stream: complaintsQuery.snapshots(),
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return Center(child: Text('Lỗi tải danh sách khiếu nại: ${snapshot.error}'));
                }
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }

                final allRecords = snapshot.data!.docs
                    .map((doc) => BorrowRecord.fromMap(doc.data() as Map<String, dynamic>, doc.id))
                    .toList();

                final filtered = allRecords.where((r) {
                  if (_statusFilter == 'Tất cả') return true;
                  final cStatus = r.complaintStatus.isEmpty ? 'Đã tiếp nhận' : r.complaintStatus;
                  return cStatus == _statusFilter;
                }).toList();

                filtered.sort((a, b) => b.borrowDate.compareTo(a.borrowDate));

                if (filtered.isEmpty) {
                  return const Center(
                    child: Text(
                      'Hiện chưa có đơn khiếu nại nào.',
                      style: TextStyle(color: _inkMuted, fontSize: 14),
                    ),
                  );
                }

                return Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 920),
                    child: ListView.builder(
                      padding: const EdgeInsets.all(16),
                      itemCount: filtered.length,
                      itemBuilder: (context, index) {
                        final record = filtered[index];
                        final cStatus = record.complaintStatus.isEmpty ? 'Đã tiếp nhận' : record.complaintStatus;
                        final customerName = record.receiverName.isNotEmpty ? record.receiverName : record.studentName;
                        final customerPhone = record.receiverPhone.isNotEmpty ? record.receiverPhone : record.studentId;

                        Color statusColor = Colors.amber.shade900;
                        Color statusBg = Colors.amber.shade50;
                        if (cStatus == 'Đang xử lý') {
                          statusColor = Colors.blue.shade800;
                          statusBg = Colors.blue.shade50;
                        } else if (cStatus == 'Đã xử lý') {
                          statusColor = Colors.green.shade800;
                          statusBg = Colors.green.shade50;
                        } else if (cStatus == 'Từ chối xử lý') {
                          statusColor = Colors.red.shade800;
                          statusBg = Colors.red.shade50;
                        }

                        return Card(
                          margin: const EdgeInsets.only(bottom: 14),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                          elevation: 2,
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.all(10),
                                      decoration: BoxDecoration(
                                        color: _brownEspresso,
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: const Icon(Icons.report_problem_rounded, color: Colors.amber, size: 22),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            'Mã đơn: ${record.orderCode}',
                                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15.5, color: _inkDark),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            'Khách hàng: $customerName  •  SĐT: $customerPhone',
                                            style: const TextStyle(fontSize: 12.5, color: _inkMuted),
                                          ),
                                        ],
                                      ),
                                    ),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                      decoration: BoxDecoration(
                                        color: statusBg,
                                        borderRadius: BorderRadius.circular(20),
                                        border: Border.all(color: statusColor.withValues(alpha: 0.3)),
                                      ),
                                      child: Text(
                                        cStatus,
                                        style: TextStyle(color: statusColor, fontSize: 11.5, fontWeight: FontWeight.bold),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 12),
                                Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: _brownCream,
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(color: _brownBorder),
                                  ),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                        children: [
                                          Text(
                                            'Sách thuê: ${record.bookTitle}',
                                            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: _inkDark),
                                          ),
                                          Text(
                                            'Số lượng: ${record.bookQuantity}',
                                            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: _brownEspresso),
                                          ),
                                        ],
                                      ),
                                      if (record.complaintCategory.isNotEmpty) ...[
                                        const SizedBox(height: 6),
                                        Text(
                                          'Phân loại: ${record.complaintCategory}',
                                          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: Colors.amber),
                                        ),
                                      ],
                                      if (record.complaintDescription.isNotEmpty) ...[
                                        const SizedBox(height: 6),
                                        Text(
                                          'Mô tả khiếu nại: ${record.complaintDescription}',
                                          style: const TextStyle(fontSize: 12.5, color: _inkDark),
                                        ),
                                      ],
                                      const SizedBox(height: 6),
                                      Text(
                                        'Thời gian mượn: ${_dateFormat.format(record.borrowDate)}',
                                        style: const TextStyle(fontSize: 11.5, color: _inkMuted),
                                      ),
                                    ],
                                  ),
                                ),
                                if (record.complaintImage.isNotEmpty) ...[
                                  const SizedBox(height: 12),
                                  const Text(
                                    'Hình ảnh minh chứng:',
                                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: _inkDark),
                                  ),
                                  const SizedBox(height: 6),
                                  GestureDetector(
                                    onTap: () => _showImagePreview(record.complaintImage),
                                    child: ClipRRect(
                                      borderRadius: BorderRadius.circular(8),
                                      child: record.complaintImage.startsWith('data:image')
                                          ? Image.memory(
                                              base64Decode(record.complaintImage.split(',').last),
                                              height: 100,
                                              width: 140,
                                              fit: BoxFit.cover,
                                            )
                                          : Image.network(
                                              record.complaintImage,
                                              height: 100,
                                              width: 140,
                                              fit: BoxFit.cover,
                                              errorBuilder: (_, __, ___) => const Icon(Icons.broken_image, size: 40),
                                            ),
                                    ),
                                  ),
                                ],
                                const SizedBox(height: 14),
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.end,
                                  children: [
                                    const Text('Phương án giải quyết:', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: _inkDark)),
                                    const SizedBox(width: 10),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: Colors.white,
                                        borderRadius: BorderRadius.circular(8),
                                        border: Border.all(color: _brownBorder),
                                      ),
                                      child: DropdownButtonHideUnderline(
                                        child: DropdownButton<String>(
                                          value: ['Đã tiếp nhận', 'Đang xử lý', 'Đã xử lý', 'Từ chối xử lý'].contains(cStatus) ? cStatus : 'Đã tiếp nhận',
                                          items: ['Đã tiếp nhận', 'Đang xử lý', 'Đã xử lý', 'Từ chối xử lý']
                                              .map((s) => DropdownMenuItem(value: s, child: Text(s, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold))))
                                              .toList(),
                                          onChanged: (val) {
                                            if (val != null) {
                                              _updateComplaintStatus(record.id, val);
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
