import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';
import 'package:image_picker/image_picker.dart';
import '../models/borrow_model.dart';

class SurchargeManagementScreen extends StatefulWidget {
  const SurchargeManagementScreen({super.key});

  @override
  State<SurchargeManagementScreen> createState() => _SurchargeManagementScreenState();
}

class _SurchargeManagementScreenState extends State<SurchargeManagementScreen> {
  final DateFormat _dateFormat = DateFormat('dd/MM/yyyy HH:mm');
  final NumberFormat _currencyFormat = NumberFormat.currency(locale: 'vi_VN', symbol: 'đ', decimalDigits: 0);
  String _statusFilter = 'Tất cả';

  static const _brownEspresso = Color(0xFF4A2C1D);
  static const _brownWood = Color(0xFF6F452B);
  static const _brownCream = Color(0xFFF6EFE9);
  static const _brownBorder = Color(0xFFE6D7C8);
  static const _pageBg = Color(0xFFFAF7F4);
  static const _inkDark = Color(0xFF2B1A12);
  static const _inkMuted = Color(0xFF7A6355);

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

  void _showAddSurchargeDialog(BorrowRecord record) {
    String selectedOption = 'Dơ sách'; // 'Dơ sách', 'Ướt sách', 'Rách sách', 'Khác'
    int autoPriceDoSach = 12000;
    int autoPriceUotSach = 15000;

    final customReasonController = TextEditingController();
    final priceController = TextEditingController();
    String imageBase64 = record.surchargeImage;
    bool isUploadingImage = false;

    if (record.hasSurcharge) {
      if (record.surchargeReason.contains('Dơ sách')) {
        selectedOption = 'Dơ sách';
      } else if (record.surchargeReason.contains('Ướt sách')) {
        selectedOption = 'Ướt sách';
      } else if (record.surchargeReason.contains('Rách sách')) {
        selectedOption = 'Rách sách';
        priceController.text = record.surchargeAmount.toString();
      } else {
        selectedOption = 'Khác';
        customReasonController.text = record.surchargeReason;
        priceController.text = record.surchargeAmount.toString();
      }
    }

    showDialog(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (ctx, setModalState) {
          int getCalculatedPrice() {
            if (selectedOption == 'Dơ sách') return autoPriceDoSach;
            if (selectedOption == 'Ướt sách') return autoPriceUotSach;
            return int.tryParse(priceController.text.trim()) ?? 0;
          }

          return Dialog(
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
                          const Icon(Icons.build_circle_rounded, color: _brownWood, size: 26),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'Gắn Phụ Thu Đơn (${record.orderCode})',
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
                          color: _brownCream,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: _brownBorder),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Mã đơn: ${record.orderCode}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: _inkDark)),
                            const SizedBox(height: 4),
                            Text('Người thuê: ${record.receiverName.isNotEmpty ? record.receiverName : record.studentName}', style: const TextStyle(fontSize: 12.5, color: _inkMuted)),
                            Text('Sách: ${record.bookTitle}', style: const TextStyle(fontSize: 12.5, color: _inkMuted)),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      const Text('Lý do phụ thu hư hao *', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5, color: _inkDark)),
                      const SizedBox(height: 8),

                      // Radio Option: Dơ sách
                      RadioListTile<String>(
                        value: 'Dơ sách',
                        groupValue: selectedOption,
                        title: Text('Dơ sách (Phụ thu ngẫu nhiên: ${_currencyFormat.format(autoPriceDoSach)})', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                        activeColor: _brownWood,
                        contentPadding: EdgeInsets.zero,
                        onChanged: (val) => setModalState(() => selectedOption = val!),
                      ),

                      // Radio Option: Ướt sách
                      RadioListTile<String>(
                        value: 'Ướt sách',
                        groupValue: selectedOption,
                        title: Text('Ướt sách (Phụ thu ngẫu nhiên: ${_currencyFormat.format(autoPriceUotSach)})', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                        activeColor: _brownWood,
                        contentPadding: EdgeInsets.zero,
                        onChanged: (val) => setModalState(() => selectedOption = val!),
                      ),

                      // Radio Option: Rách sách
                      RadioListTile<String>(
                        value: 'Rách sách',
                        groupValue: selectedOption,
                        title: const Text('Rách sách (Admin tự nhập giá phụ thu)', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                        activeColor: _brownWood,
                        contentPadding: EdgeInsets.zero,
                        onChanged: (val) => setModalState(() => selectedOption = val!),
                      ),

                      if (selectedOption == 'Rách sách') ...[
                        Padding(
                          padding: const EdgeInsets.only(left: 16, bottom: 12),
                          child: TextField(
                            controller: priceController,
                            keyboardType: TextInputType.number,
                            decoration: InputDecoration(
                              labelText: 'Giá phụ thu rách sách (VNĐ)',
                              hintText: 'Ví dụ: 20000',
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                              contentPadding: const EdgeInsets.all(12),
                            ),
                            onChanged: (_) => setModalState(() {}),
                          ),
                        ),
                      ],

                      // Radio Option: Khác
                      RadioListTile<String>(
                        value: 'Khác',
                        groupValue: selectedOption,
                        title: const Text('Khác (Điền lý do + Giá phụ thu + Tải ảnh)', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                        activeColor: _brownWood,
                        contentPadding: EdgeInsets.zero,
                        onChanged: (val) => setModalState(() => selectedOption = val!),
                      ),

                      if (selectedOption == 'Khác') ...[
                        Padding(
                          padding: const EdgeInsets.only(left: 16, bottom: 12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              TextField(
                                controller: customReasonController,
                                decoration: InputDecoration(
                                  labelText: 'Nhập lý do hư hao khác',
                                  hintText: 'Ví dụ: Mất bìa lót, vẽ bậy vào sách...',
                                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                                  contentPadding: const EdgeInsets.all(12),
                                ),
                              ),
                              const SizedBox(height: 10),
                              TextField(
                                controller: priceController,
                                keyboardType: TextInputType.number,
                                decoration: InputDecoration(
                                  labelText: 'Giá phụ thu (VNĐ)',
                                  hintText: 'Ví dụ: 15000',
                                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                                  contentPadding: const EdgeInsets.all(12),
                                ),
                                onChanged: (_) => setModalState(() {}),
                              ),
                            ],
                          ),
                        ),
                      ],

                      const SizedBox(height: 12),
                      const Text('Ảnh bằng chứng hư hao (tùy chọn)', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5, color: _inkDark)),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                              side: const BorderSide(color: _brownBorder),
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
                                          SnackBar(content: Text('Lỗi chọn ảnh: $e')),
                                        );
                                      }
                                    } finally {
                                      setModalState(() => isUploadingImage = false);
                                    }
                                  },
                            icon: const Icon(Icons.photo_camera_outlined, size: 18, color: _inkDark),
                            label: Text(
                              imageBase64.isNotEmpty ? 'Đã có ảnh minh chứng (Đổi)' : 'Tải ảnh bằng chứng lên',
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

                      const SizedBox(height: 20),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFF3E0),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: const Color(0xFFFFB74D)),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text('Tổng phí phụ thu:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5, color: _inkDark)),
                            Text(
                              _currencyFormat.format(getCalculatedPrice()),
                              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Colors.amber.shade900),
                            ),
                          ],
                        ),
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
                              backgroundColor: _brownEspresso,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                            ),
                            onPressed: () async {
                              String reasonStr = selectedOption;
                              if (selectedOption == 'Khác') {
                                reasonStr = customReasonController.text.trim();
                                if (reasonStr.isEmpty) reasonStr = 'Khác';
                              }

                              final priceInt = getCalculatedPrice();
                              if (priceInt <= 0) {
                                ScaffoldMessenger.of(ctx).showSnackBar(
                                  const SnackBar(content: Text('Vui lòng nhập số tiền phụ thu hợp lệ!')),
                                );
                                return;
                              }

                              try {
                                await FirebaseFirestore.instance.collection('borrows').doc(record.id).update({
                                  'hasSurcharge': true,
                                  'surchargeReason': reasonStr,
                                  'surchargeAmount': priceInt,
                                  'surchargeImage': imageBase64,
                                });

                                if (dialogContext.mounted) Navigator.pop(dialogContext);
                                if (mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text('Đã gắn phụ thu ${_currencyFormat.format(priceInt)} cho đơn ${record.orderCode}!'),
                                      backgroundColor: _brownWood,
                                    ),
                                  );
                                }
                              } catch (e) {
                                if (mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(content: Text('Lỗi gắn phụ thu: $e'), backgroundColor: Colors.red),
                                  );
                                }
                              }
                            },
                            child: const Text('Xác Nhận Gắn Phụ Thu', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final Query returnedBorrowsQuery = FirebaseFirestore.instance
        .collection('borrows')
        .where('status', isEqualTo: 'Đã trả');

    final filters = ['Tất cả', 'Chưa có phụ thu', 'Chờ thanh toán', 'Đã thanh toán'];

    return Scaffold(
      backgroundColor: _pageBg,
      appBar: AppBar(
        backgroundColor: _brownWood,
        foregroundColor: Colors.white,
        elevation: 0,
        title: const Text(
          'Quản Lý Phụ Thu Sách Hư Hao (Admin)',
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
              stream: returnedBorrowsQuery.snapshots(),
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return Center(child: Text('Lỗi tải đơn đã trả: ${snapshot.error}'));
                }
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }

                final allRecords = snapshot.data!.docs
                    .map((doc) => BorrowRecord.fromMap(doc.data() as Map<String, dynamic>, doc.id))
                    .toList();

                final filtered = allRecords.where((r) {
                  if (_statusFilter == 'Tất cả') return true;
                  if (_statusFilter == 'Chưa có phụ thu') return !r.hasSurcharge;
                  if (_statusFilter == 'Chờ thanh toán') return r.hasSurcharge && !r.surchargePaid;
                  if (_statusFilter == 'Đã thanh toán') return r.hasSurcharge && r.surchargePaid;
                  return true;
                }).toList();

                filtered.sort((a, b) => b.borrowDate.compareTo(a.borrowDate));

                if (filtered.isEmpty) {
                  return const Center(
                    child: Text(
                      'Không có đơn hàng nào trong mục này.',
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
                        final customerName = record.receiverName.isNotEmpty ? record.receiverName : record.studentName;
                        final customerPhone = record.receiverPhone.isNotEmpty ? record.receiverPhone : record.studentId;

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
                                      child: const Icon(Icons.assignment_turned_in_rounded, color: Colors.white, size: 22),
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
                                            'Người thuê: $customerName  •  SĐT: $customerPhone',
                                            style: const TextStyle(fontSize: 12.5, color: _inkMuted),
                                          ),
                                        ],
                                      ),
                                    ),
                                    if (record.hasSurcharge)
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                        decoration: BoxDecoration(
                                          color: record.surchargePaid ? Colors.green.shade50 : Colors.amber.shade50,
                                          borderRadius: BorderRadius.circular(20),
                                          border: Border.all(color: record.surchargePaid ? Colors.green : Colors.amber.shade700),
                                        ),
                                        child: Text(
                                          record.surchargePaid ? 'Đã thanh toán phụ thu' : 'Chờ thanh toán phụ thu',
                                          style: TextStyle(
                                            color: record.surchargePaid ? Colors.green.shade800 : Colors.amber.shade900,
                                            fontSize: 11.5,
                                            fontWeight: FontWeight.bold,
                                          ),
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
                                      Text(
                                        'Sách mượn: ${record.bookTitle}',
                                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: _inkDark),
                                      ),
                                      const SizedBox(height: 4),
                                      Row(
                                        children: [
                                          Text('Ngày mượn: ${_dateFormat.format(record.borrowDate)}', style: const TextStyle(fontSize: 12, color: _inkMuted)),
                                          const SizedBox(width: 16),
                                          Text('Hạn trả: ${_dateFormat.format(record.dueDate)}', style: const TextStyle(fontSize: 12, color: _brownWood, fontWeight: FontWeight.bold)),
                                        ],
                                      ),
                                      if (record.hasSurcharge) ...[
                                        const Divider(height: 16),
                                        Text(
                                          'Lý do phụ thu: ${record.surchargeReason}',
                                          style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: Colors.amber.shade900),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          'Phí phụ thu: ${_currencyFormat.format(record.surchargeAmount)}',
                                          style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Colors.amber.shade900),
                                        ),
                                        if (record.surchargeImage.isNotEmpty) ...[
                                          const SizedBox(height: 8),
                                          GestureDetector(
                                            onTap: () => _showImagePreview(record.surchargeImage),
                                            child: Row(
                                              children: [
                                                const Icon(Icons.image, size: 16, color: _brownWood),
                                                const SizedBox(width: 4),
                                                const Text('Xem ảnh bằng chứng hư hao', style: TextStyle(fontSize: 12, color: _brownWood, decoration: TextDecoration.underline)),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ],
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 12),
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.end,
                                  children: [
                                    OutlinedButton.icon(
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor: _brownWood,
                                        side: const BorderSide(color: _brownBorder),
                                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                      ),
                                      onPressed: () => _showAddSurchargeDialog(record),
                                      icon: Icon(record.hasSurcharge ? Icons.edit_note_rounded : Icons.add_moderator_rounded, size: 18),
                                      label: Text(
                                        record.hasSurcharge ? 'Chỉnh sửa phụ thu' : 'Gắn phí phụ thu',
                                        style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold),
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
