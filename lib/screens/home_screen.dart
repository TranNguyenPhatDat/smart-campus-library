import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:intl/intl.dart';
import '../models/book_model.dart';
import '../models/borrow_model.dart';
import 'my_borrows_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _currentPage = 1;
  static const int _itemsPerPage = 8;
  final NumberFormat _currencyFormat = NumberFormat.currency(locale: 'vi_VN', symbol: 'đ', decimalDigits: 0);

  int _currentBannerIndex = 0;
  final PageController _bannerPageController = PageController();

  String _searchQuery = '';
  String _selectedCategory = 'Tất cả';
  List<String> _categories = [
    'Tất cả',
    'Phân tích kinh tế',
    'Văn học',
    'Học Ngoại Ngữ',
    'Tâm lí',
    'Khoa học kỹ thuật',
    'CNTT',
    'Kinh tế',
  ];
  final TextEditingController _searchController = TextEditingController();

  String _userName = 'Đang tải...';
  String _userMssv = '';
  bool _isAdmin = false;

  // Brown & White Color Palette
  static const _brownDark = Color(0xFF3E2723);    // Warm Coffee
  static const _brownMain = Color(0xFF5D4037);    // Deep Warm Brown
  static const _brownLight = Color(0xFF8D6E63);   // Soft Warm Brown
  static const _brownSoft = Color(0xFFEFEBE9);    // Soft Cream Brown
  static const _brownMuted = Color(0xFF8D6E63);   // Muted Brown
  static const _creamBg = Color(0xFFFAF8F5);      // Creamy White Background
  static const _borderBrown = Color(0xFFE8DCD5);  // Soft Border Color
  static const _textDark = Color(0xFF3E2723);     // Dark Brown Text
  static const _textMuted = Color(0xFF795548);    // Muted Brown Text
  static const _accentGreen = Color(0xFF4CAF50);  // Green Highlight for Chips

  StreamSubscription<QuerySnapshot>? _categoriesSubscription;

  @override
  void initState() {
    super.initState();
    _loadUserProfile();
    _listenToCategories();
  }

  @override
  void dispose() {
    _categoriesSubscription?.cancel();
    _searchController.dispose();
    _bannerPageController.dispose();
    super.dispose();
  }

  void _listenToCategories() {
    _categoriesSubscription = FirebaseFirestore.instance
        .collection('categories')
        .snapshots()
        .listen((snapshot) {
      if (!mounted) return;
      final defaultList = [
        'Tất cả',
        'Phân tích kinh tế',
        'Văn học',
        'Học Ngoại Ngữ',
        'Tâm lí',
        'Khoa học kỹ thuật',
        'CNTT',
        'Kinh tế',
      ];

      final dbCategories = snapshot.docs
          .map((doc) {
            final data = doc.data() as Map<String, dynamic>;
            return data['name']?.toString() ?? doc.id;
          })
          .where((name) => name.trim().isNotEmpty)
          .toList();

      final merged = <String>[];
      for (final cat in [...defaultList, ...dbCategories]) {
        if (!merged.any((c) => c.toLowerCase() == cat.toLowerCase())) {
          merged.add(cat);
        }
      }

      setState(() {
        _categories = merged;
      });
    });
  }

  Future<void> _loadUserProfile() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    final userRef = FirebaseFirestore.instance.collection('users').doc(user.uid);
    final doc = await userRef.get();
    final emailLower = (user.email ?? '').toLowerCase();
    final inferredAdmin = emailLower.contains('admin') || emailLower.contains('thuthu');

    if (doc.exists && mounted) {
      final data = doc.data()!;
      final roleFromDb = data['role'] == 'admin' || inferredAdmin;
      setState(() {
        _userName = (data['fullName'] as String?)?.trim().isNotEmpty == true
            ? data['fullName']
            : (user.email ?? 'Người dùng');
        _userMssv = (data['studentId'] as String?)?.trim().isNotEmpty == true
            ? data['studentId']
            : 'Chưa cập nhật';
        _isAdmin = roleFromDb;
      });
    } else {
      final defaultName = user.email?.split('@').first ?? 'Người dùng';
      final defaultRole = inferredAdmin ? 'admin' : 'student';
      await userRef.set({
        'fullName': defaultName,
        'studentId': inferredAdmin ? 'CB001' : 'Chưa cập nhật',
        'email': user.email ?? '',
        'role': defaultRole,
        'createdAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      if (mounted) {
        setState(() {
          _userName = defaultName;
          _userMssv = inferredAdmin ? 'CB001' : 'Chưa cập nhật';
          _isAdmin = inferredAdmin;
        });
      }
    }
  }

  // Hiển thị ảnh bìa từ chuỗi Base64 hoặc URL mạng
  Widget _buildCoverImageWidget(String coverData, {BoxFit fit = BoxFit.contain}) {
    if (coverData.startsWith('data:image')) {
      try {
        final base64Str = coverData.split(',').last;
        final bytes = base64Decode(base64Str);
        return Image.memory(
          bytes,
          fit: fit,
          errorBuilder: (_, __, ___) => _buildFallbackCover(),
        );
      } catch (_) {
        return _buildFallbackCover();
      }
    }

    if (coverData.startsWith('http://') || coverData.startsWith('https://')) {
      return Image.network(
        coverData,
        fit: fit,
        errorBuilder: (_, __, ___) => _buildFallbackCover(),
      );
    }

    return _buildFallbackCover();
  }

  Widget _buildFallbackCover() {
    return Container(
      color: const Color(0xFFEFEBE9),
      child: const Center(
        child: Icon(Icons.book_rounded, size: 48, color: _brownLight),
      ),
    );
  }

  // Thêm Thể Loại Sách Mới
  void _showAddCategoryDialog({Function(String)? onCategoryAdded}) {
    final catController = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Row(
          children: [
            Icon(Icons.category, color: _brownMain),
            SizedBox(width: 8),
            Text('Thêm Thể Loại Sách Mới', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: _textDark)),
          ],
        ),
        content: SizedBox(
          width: 360,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Nhập tên thể loại sách bạn muốn bổ sung vào hệ thống:',
                style: TextStyle(fontSize: 13, color: _textMuted),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: catController,
                autofocus: true,
                decoration: InputDecoration(
                  labelText: 'Tên thể loại *',
                  hintText: 'Ví dụ: Kỹ Năng Sống, Lịch Sử...',
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(color: _brownMain, width: 1.5),
                  ),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Hủy', style: TextStyle(color: _textMuted)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: _brownMain,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            onPressed: () async {
              final newCat = catController.text.trim();
              if (newCat.isEmpty) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Vui lòng nhập tên thể loại!'), backgroundColor: Colors.orange),
                );
                return;
              }
              if (_categories.any((c) => c.toLowerCase() == newCat.toLowerCase())) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Thể loại này đã tồn tại!'), backgroundColor: Colors.orange),
                );
                return;
              }

              try {
                await FirebaseFirestore.instance.collection('categories').doc(newCat).set({
                  'name': newCat,
                  'createdAt': FieldValue.serverTimestamp(),
                });
                if (!mounted) return;
                setState(() {
                  if (!_categories.contains(newCat)) {
                    _categories.add(newCat);
                  }
                });
                Navigator.pop(ctx);
                if (onCategoryAdded != null) {
                  onCategoryAdded(newCat);
                }
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('Đã thêm thể loại "$newCat" thành công!'), backgroundColor: Colors.green),
                );
              } catch (e) {
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Lỗi thêm thể loại: $e'), backgroundColor: Colors.redAccent),
                  );
                }
              }
            },
            child: const Text('Thêm Mới'),
          ),
        ],
      ),
    );
  }

  // Xóa thể loại sách
  Future<void> _deleteCategory(String categoryName, List<Book> allBooks, VoidCallback onSuccess) async {
    final count = allBooks.where((b) => b.category.toLowerCase() == categoryName.toLowerCase()).length;

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        title: const Text('Xác nhận xóa thể loại', style: TextStyle(fontWeight: FontWeight.bold, color: _textDark)),
        content: Text(
          count > 0
              ? 'Thể loại "$categoryName" đang có $count đầu sách. Bạn có chắc chắn muốn xóa thể loại này không?'
              : 'Bạn có chắc chắn muốn xóa thể loại "$categoryName" không?',
          style: const TextStyle(fontSize: 14, color: _textDark),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Hủy', style: TextStyle(color: _textMuted)),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.redAccent),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Xóa'),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    try {
      await FirebaseFirestore.instance.collection('categories').doc(categoryName).delete();
      if (!mounted) return;
      setState(() {
        _categories.removeWhere((c) => c.toLowerCase() == categoryName.toLowerCase());
        if (_selectedCategory.toLowerCase() == categoryName.toLowerCase()) {
          _selectedCategory = 'Tất cả';
        }
      });
      onSuccess();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Đã xóa thể loại "$categoryName"!'), backgroundColor: Colors.green),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Lỗi xóa thể loại: $e'), backgroundColor: Colors.redAccent),
        );
      }
    }
  }

  // Chỉnh sửa tên thể loại sách
  Future<void> _editCategoryName(String oldName, List<Book> allBooks, VoidCallback onSuccess) async {
    final editController = TextEditingController(text: oldName);

    final newName = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Row(
          children: [
            Icon(Icons.edit, color: _brownMain),
            SizedBox(width: 8),
            Text('Đổi Tên Thể Loại Sách', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: _textDark)),
          ],
        ),
        content: SizedBox(
          width: 360,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Nhập tên mới cho thể loại sách này:',
                style: TextStyle(fontSize: 13, color: _textMuted),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: editController,
                autofocus: true,
                decoration: InputDecoration(
                  labelText: 'Tên thể loại mới *',
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(color: _brownMain, width: 1.5),
                  ),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, null),
            child: const Text('Hủy', style: TextStyle(color: _textMuted)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: _brownMain,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            onPressed: () {
              final val = editController.text.trim();
              if (val.isEmpty) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Tên thể loại không được để trống!'), backgroundColor: Colors.orange),
                );
                return;
              }
              if (val.toLowerCase() != oldName.toLowerCase() &&
                  _categories.any((c) => c.toLowerCase() == val.toLowerCase())) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Tên thể loại này đã tồn tại!'), backgroundColor: Colors.orange),
                );
                return;
              }
              Navigator.pop(ctx, val);
            },
            child: const Text('Lưu Thay Đổi'),
          ),
        ],
      ),
    );

    if (newName == null || newName.trim().isEmpty || newName.trim() == oldName) return;

    final trimmedNewName = newName.trim();

    try {
      // 1. Tạo document thể loại mới trong Firestore
      await FirebaseFirestore.instance.collection('categories').doc(trimmedNewName).set({
        'name': trimmedNewName,
        'createdAt': FieldValue.serverTimestamp(),
      });

      // 2. Xóa document thể loại cũ
      await FirebaseFirestore.instance.collection('categories').doc(oldName).delete();

      // 3. Cập nhật tên thể loại cho các cuốn sách thuộc thể loại này trong Firestore
      final booksToUpdate = allBooks.where((b) =>
          b.categories.any((c) => c.toLowerCase() == oldName.toLowerCase()) ||
          b.category.toLowerCase().contains(oldName.toLowerCase())
      ).toList();

      for (final book in booksToUpdate) {
        final updatedCategories = book.categories.map((c) {
          return c.toLowerCase() == oldName.toLowerCase() ? trimmedNewName : c;
        }).toList();

        await FirebaseFirestore.instance.collection('books').doc(book.id).update({
          'category': updatedCategories.join(', '),
          'categories': updatedCategories,
        });
      }

      if (!mounted) return;
      setState(() {
        final idx = _categories.indexWhere((c) => c.toLowerCase() == oldName.toLowerCase());
        if (idx != -1) {
          _categories[idx] = trimmedNewName;
        }
        if (_selectedCategory.toLowerCase() == oldName.toLowerCase()) {
          _selectedCategory = trimmedNewName;
        }
      });

      onSuccess();

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Đã đổi tên thể loại từ "$oldName" thành "$trimmedNewName"!'),
          backgroundColor: Colors.green,
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Lỗi cập nhật tên thể loại: $e'), backgroundColor: Colors.redAccent),
        );
      }
    }
  }

  // Giao diện Quản Lý Thể Loại Sách (Admin)
  void _showCategoryManagementDialog() {
    showDialog(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final categoriesWithoutAll = _categories.where((c) => c != 'Tất cả').toList();

          return AlertDialog(
            backgroundColor: Colors.white,
            surfaceTintColor: Colors.transparent,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            title: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Row(
                  children: [
                    Icon(Icons.category_rounded, color: _brownMain),
                    SizedBox(width: 8),
                    Text(
                      '🏷️ Quản Lý Thể Loại Sách',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: _textDark),
                    ),
                  ],
                ),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _brownMain,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                  onPressed: () {
                    _showAddCategoryDialog(
                      onCategoryAdded: (_) {
                        setDialogState(() {});
                      },
                    );
                  },
                  icon: const Icon(Icons.add_circle_outline, size: 18),
                  label: const Text('Thêm Thể Loại Sách', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                ),
              ],
            ),
            content: SizedBox(
              width: 680,
              height: 520,
              child: StreamBuilder<QuerySnapshot>(
                stream: FirebaseFirestore.instance.collection('books').snapshots(),
                builder: (context, snapshot) {
                  final allBooks = snapshot.hasData
                      ? snapshot.data!.docs
                          .map((doc) => Book.fromMap(doc.data() as Map<String, dynamic>, doc.id))
                          .toList()
                      : <Book>[];

                  if (categoriesWithoutAll.isEmpty) {
                    return const Center(child: Text('Chưa có thể loại sách nào.', style: TextStyle(color: _textMuted)));
                  }

                  return ListView.builder(
                    itemCount: categoriesWithoutAll.length,
                    itemBuilder: (context, index) {
                      final cat = categoriesWithoutAll[index];
                      final categoryBooks = allBooks.where((b) =>
                          b.categories.any((c) => c.toLowerCase() == cat.toLowerCase()) ||
                          b.category.toLowerCase().contains(cat.toLowerCase())
                      ).toList();

                      return Card(
                        margin: const EdgeInsets.symmetric(vertical: 6),
                        color: _creamBg,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                          side: const BorderSide(color: _borderBrown),
                        ),
                        child: ExpansionTile(
                          leading: Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: _brownSoft,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: const Icon(Icons.bookmark_rounded, color: _brownMain, size: 20),
                          ),
                          title: Text(
                            cat,
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: _textDark),
                          ),
                          subtitle: Text(
                            '${categoryBooks.length} đầu sách',
                            style: const TextStyle(fontSize: 12, color: _textMuted),
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                icon: const Icon(Icons.edit_outlined, color: _brownMain, size: 20),
                                tooltip: 'Sửa tên thể loại',
                                onPressed: () => _editCategoryName(cat, allBooks, () => setDialogState(() {})),
                              ),
                              IconButton(
                                icon: const Icon(Icons.delete_outline_rounded, color: Colors.redAccent, size: 20),
                                tooltip: 'Xóa thể loại này',
                                onPressed: () => _deleteCategory(cat, allBooks, () => setDialogState(() {})),
                              ),
                              const Icon(Icons.expand_more_rounded, color: _textMuted),
                            ],
                          ),
                          children: [
                            Container(
                              color: Colors.white,
                              padding: const EdgeInsets.all(12),
                              child: categoryBooks.isEmpty
                                  ? Row(
                                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                      children: [
                                        const Text('Chưa có sách nào thuộc thể loại này.', style: TextStyle(fontStyle: FontStyle.italic, color: _textMuted, fontSize: 13)),
                                        TextButton.icon(
                                          onPressed: () {
                                            Navigator.pop(dialogContext);
                                            _showBookDialog(initialCategory: cat);
                                          },
                                          icon: const Icon(Icons.add, size: 16),
                                          label: const Text('Thêm sách mới'),
                                        ),
                                      ],
                                    )
                                  : Column(
                                      children: categoryBooks.map((book) {
                                        return Container(
                                          margin: const EdgeInsets.symmetric(vertical: 4),
                                          padding: const EdgeInsets.all(8),
                                          decoration: BoxDecoration(
                                            color: _creamBg,
                                            borderRadius: BorderRadius.circular(8),
                                            border: Border.all(color: _borderBrown.withValues(alpha: 0.5)),
                                          ),
                                          child: Row(
                                            children: [
                                              ClipRRect(
                                                borderRadius: BorderRadius.circular(6),
                                                child: Container(
                                                  width: 40,
                                                  height: 50,
                                                  color: Colors.white,
                                                  child: _buildCoverImageWidget(book.coverImage),
                                                ),
                                              ),
                                              const SizedBox(width: 10),
                                              Expanded(
                                                child: Column(
                                                  crossAxisAlignment: CrossAxisAlignment.start,
                                                  children: [
                                                    Text(
                                                      book.title,
                                                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: _textDark),
                                                      maxLines: 1,
                                                      overflow: TextOverflow.ellipsis,
                                                    ),
                                                    Text(
                                                      'Tác giả: ${book.author} | Kho: ${book.availableCopies} | ${_currencyFormat.format(book.pricePerDay)}/ngày',
                                                      style: const TextStyle(fontSize: 11, color: _textMuted),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                              OutlinedButton.icon(
                                                style: OutlinedButton.styleFrom(
                                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                                  side: const BorderSide(color: _brownLight),
                                                ),
                                                onPressed: () {
                                                  Navigator.pop(dialogContext);
                                                  _showBookDialog(book: book);
                                                },
                                                icon: const Icon(Icons.edit, size: 14, color: _brownMain),
                                                label: const Text('Sửa', style: TextStyle(fontSize: 11, color: _brownMain)),
                                              ),
                                            ],
                                          ),
                                        );
                                      }).toList(),
                                    ),
                            ),
                          ],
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
                child: const Text('Đóng', style: TextStyle(color: _textMuted)),
              ),
            ],
          );
        },
      ),
    );
  }

  // Quản lý Sách (Thêm / Sửa / Xóa + Thiết lập Giá Thuê/Ngày) dành riêng cho Admin
  void _showBookDialog({Book? book, String? initialCategory}) {
    final titleController = TextEditingController(text: book?.title ?? '');
    final authorController = TextEditingController(text: book?.author ?? '');
    final locationController = TextEditingController(text: book?.location ?? '');
    final copiesController = TextEditingController(text: book?.availableCopies.toString() ?? '5');
    final priceController = TextEditingController(text: book?.pricePerDay.toString() ?? '5000');
    final descController = TextEditingController(text: book?.description ?? '');
    final imageController = TextEditingController(text: book?.coverImage ?? '');

    // Khởi tạo danh sách các thể loại đã chọn
    List<String> selectedCategories = [];
    if (book != null) {
      selectedCategories = List<String>.from(book.categories);
    } else if (initialCategory != null && initialCategory.isNotEmpty) {
      selectedCategories = [initialCategory];
    } else {
      selectedCategories = [_categories.length > 1 ? _categories[1] : 'CNTT'];
    }

    String imageType = book?.coverImage.startsWith('data:image') == true ? 'base64' : 'url';

    Future<void> pickImage() async {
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
        imageController.text = base64String;
        imageType = 'base64';
        (context as Element).markNeedsBuild();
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
          title: Text(
            book == null ? 'Thêm Sách Mới (Admin)' : 'Chỉnh Sửa Thông Tin Sách (Admin)',
            style: const TextStyle(fontWeight: FontWeight.bold, color: _textDark),
          ),
          content: SingleChildScrollView(
            child: SizedBox(
              width: 500,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: titleController,
                    decoration: const InputDecoration(labelText: 'Tên sách *'),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: authorController,
                    decoration: const InputDecoration(labelText: 'Tác giả *'),
                  ),
                  const SizedBox(height: 14),

                  // Khối Chọn Nhiều Thể Loại
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Thể loại sách (có thể chọn nhiều) *',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: _textDark),
                      ),
                      TextButton.icon(
                        style: TextButton.styleFrom(padding: EdgeInsets.zero, minimumSize: const Size(0, 0)),
                        onPressed: () {
                          _showAddCategoryDialog(
                            onCategoryAdded: (newCat) {
                              setDialogState(() {
                                if (!selectedCategories.contains(newCat)) {
                                  selectedCategories.add(newCat);
                                }
                              });
                            },
                          );
                        },
                        icon: const Icon(Icons.add, size: 16, color: _brownMain),
                        label: const Text('Thêm thể loại mới', style: TextStyle(fontSize: 12, color: _brownMain, fontWeight: FontWeight.bold)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.all(10),
                    width: double.infinity,
                    decoration: BoxDecoration(
                      color: _creamBg,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: _borderBrown),
                    ),
                    child: Builder(
                      builder: (context) {
                        final allOptions = _categories.where((c) => c != 'Tất cả').toList();
                        for (final sc in selectedCategories) {
                          if (!allOptions.contains(sc)) {
                            allOptions.add(sc);
                          }
                        }

                        return Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: allOptions.map((catName) {
                            final isSelected = selectedCategories.contains(catName);
                            return FilterChip(
                              selected: isSelected,
                              label: Text(
                                catName,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                                  color: isSelected ? _brownDark : _textDark,
                                ),
                              ),
                              selectedColor: const Color(0xFFE8F5E9),
                              backgroundColor: Colors.white,
                              checkmarkColor: _accentGreen,
                              side: BorderSide(
                                color: isSelected ? _accentGreen : _borderBrown,
                                width: isSelected ? 1.5 : 1.0,
                              ),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                              onSelected: (bool selected) {
                                setDialogState(() {
                                  if (selected) {
                                    if (!selectedCategories.contains(catName)) {
                                      selectedCategories.add(catName);
                                    }
                                  } else {
                                    if (selectedCategories.length > 1) {
                                      selectedCategories.remove(catName);
                                    } else {
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        const SnackBar(
                                          content: Text('Sách phải có ít nhất 1 thể loại!'),
                                          backgroundColor: Colors.orange,
                                          duration: Duration(seconds: 2),
                                        ),
                                      );
                                    }
                                  }
                                });
                              },
                            );
                          }).toList(),
                        );
                      },
                    ),
                  ),

                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: copiesController,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(labelText: 'Số lượng kho *'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: priceController,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(labelText: 'Giá thuê / 1 ngày (VNĐ) *'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: descController,
                    maxLines: 2,
                    decoration: const InputDecoration(labelText: 'Mô tả tóm tắt'),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: imageController,
                          decoration: InputDecoration(
                            labelText: imageType == 'url' ? 'URL Ảnh Bìa' : 'Ảnh Base64 đã chọn',
                            hintText: 'https://...',
                          ),
                          onChanged: (_) => setDialogState(() {}),
                        ),
                      ),
                      const SizedBox(width: 8),
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _brownSoft,
                          foregroundColor: _brownDark,
                        ),
                        onPressed: () async {
                          await pickImage();
                          setDialogState(() {});
                        },
                        icon: const Icon(Icons.image_search_rounded, size: 18),
                        label: const Text('Chọn ảnh'),
                      ),
                    ],
                  ),
                  if (imageController.text.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Container(
                      height: 100,
                      decoration: BoxDecoration(
                        border: Border.all(color: _borderBrown),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: _buildCoverImageWidget(imageController.text),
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
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: _brownMain),
              onPressed: () async {
                final title = titleController.text.trim();
                final author = authorController.text.trim();
                final copies = int.tryParse(copiesController.text.trim()) ?? 0;
                final pricePerDay = int.tryParse(priceController.text.trim()) ?? 5000;

                if (title.isEmpty || author.isEmpty) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Vui lòng nhập Tên sách và Tác giả!')),
                  );
                  return;
                }

                if (selectedCategories.isEmpty) {
                  selectedCategories = ['Khác'];
                }

                final bookData = {
                  'title': title,
                  'author': author,
                  'category': selectedCategories.join(', '),
                  'categories': selectedCategories,
                  'location': locationController.text.trim(),
                  'availableCopies': copies,
                  'pricePerDay': pricePerDay,
                  'description': descController.text.trim(),
                  'coverImage': imageController.text.trim(),
                };

                final collection = FirebaseFirestore.instance.collection('books');
                if (book == null) {
                  await collection.add({
                    ...bookData,
                    'borrowCount': 0,
                    'createdAt': FieldValue.serverTimestamp(),
                  });
                } else {
                  await collection.doc(book.id).update(bookData);
                }

                if (mounted) {
                  Navigator.pop(dialogContext);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(book == null ? 'Đã thêm sách mới!' : 'Đã cập nhật sách!'),
                      backgroundColor: _brownMain,
                    ),
                  );
                }
              },
              child: Text(book == null ? 'Thêm mới' : 'Cập nhật'),
            ),
          ],
        ),
      ),
    );
  }

  void _confirmDeleteBook(Book book) {
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Xác nhận xóa sách (Admin)'),
        content: Text('Bạn có chắc chắn muốn xóa đầu sách "${book.title}" khỏi hệ thống?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Hủy'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.redAccent),
            onPressed: () async {
              await FirebaseFirestore.instance.collection('books').doc(book.id).delete();
              if (mounted) {
                Navigator.pop(dialogContext);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('Đã xóa "${book.title}"')),
                );
              }
            },
            child: const Text('Xóa sách'),
          ),
        ],
      ),
    );
  }

  // Sinh viên Đặt Thuê Sách
  void _showBorrowDialog(Book book) {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    final nameController = TextEditingController(text: _userName);
    final mssvController = TextEditingController(text: _userMssv);
    final phoneController = TextEditingController();
    final addressController = TextEditingController(text: 'Nhận trực tiếp tại quầy');

    String deliveryOption = 'at_counter'; // 'at_counter' (Nhận tại quầy) or 'delivery' (Giao tận nơi)

    int daysToBorrow = 7;
    DateTime startDate = DateTime.now();
    DateTime endDate = DateTime.now().add(const Duration(days: 7));
    bool isCustomRange = false;

    showDialog(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final totalRentalFee = book.pricePerDay * daysToBorrow;

          return AlertDialog(
            backgroundColor: Colors.white,
            surfaceTintColor: Colors.transparent,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            title: Row(
              children: [
                const Icon(Icons.bookmark_add_rounded, color: _brownMain),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Thuê Sách: ${book.title}',
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: _textDark),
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
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFAF8F5),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: _borderBrown),
                      ),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 50,
                            height: 70,
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(6),
                              child: _buildCoverImageWidget(book.coverImage),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(book.title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                                Text('Tác giả: ${book.author}', style: const TextStyle(fontSize: 12, color: _textMuted)),
                                Text('Giá thuê: ${_currencyFormat.format(book.pricePerDay)}/ngày', style: const TextStyle(fontSize: 12, color: _brownMain, fontWeight: FontWeight.w600)),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    const Text('📦 Thông tin người nhận:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: _textDark)),
                    const SizedBox(height: 8),
                    TextField(
                      controller: nameController,
                      decoration: const InputDecoration(labelText: 'Tên người nhận *'),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: phoneController,
                            keyboardType: TextInputType.phone,
                            decoration: const InputDecoration(labelText: 'Số điện thoại *'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextField(
                            controller: mssvController,
                            decoration: const InputDecoration(labelText: 'Mã số SV / Cán bộ *'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),

                    // Lựa chọn Hình thức nhận sách (Nhận tại quầy / Giao tận nơi)
                    const Text('🚚 Chọn hình thức nhận sách *:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: _textDark)),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Expanded(
                          child: ChoiceChip(
                            label: const Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(Icons.storefront_rounded, size: 16),
                                SizedBox(width: 6),
                                Text('Nhận tại quầy'),
                              ],
                            ),
                            selected: deliveryOption == 'at_counter',
                            selectedColor: _brownMain,
                            backgroundColor: _brownSoft,
                            labelStyle: TextStyle(
                              color: deliveryOption == 'at_counter' ? Colors.white : _textDark,
                              fontWeight: FontWeight.bold,
                              fontSize: 12.5,
                            ),
                            onSelected: (val) {
                              if (val) {
                                setDialogState(() {
                                  deliveryOption = 'at_counter';
                                  addressController.text = 'Nhận trực tiếp tại quầy';
                                });
                              }
                            },
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: ChoiceChip(
                            label: const Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(Icons.local_shipping_rounded, size: 16),
                                SizedBox(width: 6),
                                Text('Giao tận nơi'),
                              ],
                            ),
                            selected: deliveryOption == 'delivery',
                            selectedColor: _brownMain,
                            backgroundColor: _brownSoft,
                            labelStyle: TextStyle(
                              color: deliveryOption == 'delivery' ? Colors.white : _textDark,
                              fontWeight: FontWeight.bold,
                              fontSize: 12.5,
                            ),
                            onSelected: (val) {
                              if (val) {
                                setDialogState(() {
                                  deliveryOption = 'delivery';
                                  if (addressController.text == 'Nhận trực tiếp tại quầy') {
                                    addressController.clear();
                                  }
                                });
                              }
                            },
                          ),
                        ),
                      ],
                    ),

                    // Ô nhập địa chỉ chỉ hiện khi chọn Giao tận nơi
                    if (deliveryOption == 'delivery') ...[
                      const SizedBox(height: 10),
                      TextField(
                        controller: addressController,
                        autofocus: true,
                        decoration: const InputDecoration(
                          labelText: 'Địa chỉ nhận sách *',
                          hintText: 'VD: KTX Ký túc xá A / Số 123 Đường B...',
                        ),
                      ),
                    ],

                    const SizedBox(height: 16),

                    const Text('⏱️ Chọn thời hạn thuê:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: _textDark)),
                    const SizedBox(height: 6),
                    Row(
                      children: [7, 14, 21, 30].map((days) {
                        final selected = !isCustomRange && daysToBorrow == days;
                        return Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: ChoiceChip(
                            label: Text('$days ngày'),
                            selected: selected,
                            selectedColor: _brownMain,
                            backgroundColor: _brownSoft,
                            labelStyle: TextStyle(
                              color: selected ? Colors.white : _textDark,
                              fontWeight: FontWeight.w600,
                              fontSize: 12,
                            ),
                            onSelected: (_) => setDialogState(() {
                              isCustomRange = false;
                              daysToBorrow = days;
                              startDate = DateTime.now();
                              endDate = startDate.add(Duration(days: days));
                            }),
                          ),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 8),

                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        side: BorderSide(color: isCustomRange ? _brownMain : _borderBrown),
                        backgroundColor: isCustomRange ? _brownSoft : Colors.white,
                      ),
                      onPressed: () async {
                        final picked = await showDateRangePicker(
                          context: context,
                          firstDate: DateTime.now(),
                          lastDate: DateTime.now().add(const Duration(days: 365)),
                          initialDateRange: DateTimeRange(start: startDate, end: endDate),
                        );

                        if (picked != null) {
                          setDialogState(() {
                            isCustomRange = true;
                            startDate = picked.start;
                            endDate = picked.end;
                            final diff = picked.end.difference(picked.start).inDays;
                            daysToBorrow = diff <= 0 ? 1 : diff;
                          });
                        }
                      },
                      icon: const Icon(Icons.date_range_rounded, size: 18, color: _brownMain),
                      label: Text(
                        isCustomRange
                            ? 'Từ ${DateFormat('dd/MM').format(startDate)} đến ${DateFormat('dd/MM').format(endDate)} ($daysToBorrow ngày)'
                            : '📅 Chọn ngày mượn & trả cụ thể',
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: _textDark),
                      ),
                    ),
                    const SizedBox(height: 14),

                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEFEBE9),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('$daysToBorrow ngày x ${_currencyFormat.format(book.pricePerDay)}:', style: const TextStyle(fontSize: 12.5, color: _textDark)),
                          Text(
                            _currencyFormat.format(totalRentalFee),
                            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: _brownMain),
                          ),
                        ],
                      ),
                    ),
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
                style: FilledButton.styleFrom(backgroundColor: _brownMain),
                onPressed: () async {
                  final receiverName = nameController.text.trim();
                  final studentId = mssvController.text.trim();
                  final phone = phoneController.text.trim();
                  final address = deliveryOption == 'at_counter'
                      ? 'Nhận trực tiếp tại quầy'
                      : addressController.text.trim();

                  if (receiverName.isEmpty || studentId.isEmpty || phone.isEmpty) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Vui lòng nhập Tên người nhận, SĐT và MSSV/Mã cán bộ!')),
                    );
                    return;
                  }

                  if (deliveryOption == 'delivery' && address.isEmpty) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Vui lòng nhập Địa chỉ nhận sách khi chọn Giao tận nơi!')),
                    );
                    return;
                  }

                  if (book.availableCopies <= 0) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Đầu sách này tạm thời đã hết trong kho!')),
                    );
                    return;
                  }

                  final firestore = FirebaseFirestore.instance;
                  final batch = firestore.batch();

                  final borrowRef = firestore.collection('borrows').doc();
                  batch.set(borrowRef, {
                    'bookId': book.id,
                    'bookTitle': book.title,
                    'userId': user.uid,
                    'studentName': _userName,
                    'studentId': studentId,
                    'receiverName': receiverName,
                    'receiverPhone': phone,
                    'deliveryAddress': address,
                    'borrowDate': Timestamp.fromDate(startDate),
                    'dueDate': Timestamp.fromDate(endDate),
                    'status': 'Đang mượn',
                    'orderStatus': 'Đã tiếp nhận',
                    'pricePerDay': book.pricePerDay,
                    'rentalDays': daysToBorrow,
                    'totalRentalFee': totalRentalFee,
                    'lateFeePerDay': 10000,
                    'isPaid': false,
                    'paymentMethod': 'Chưa thanh toán',
                  });

                  final bookRef = firestore.collection('books').doc(book.id);
                  batch.set(bookRef, {
                    'availableCopies': FieldValue.increment(-1),
                    'borrowCount': FieldValue.increment(1),
                  }, SetOptions(merge: true));

                  await batch.commit();

                  if (mounted) {
                    Navigator.pop(dialogContext);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: const Text('Đã đặt thuê sách thành công! Đơn hàng đang được chuẩn bị.'),
                        backgroundColor: _brownMain,
                        action: SnackBarAction(
                          label: 'Xem đơn hàng',
                          textColor: Colors.white,
                          onPressed: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(builder: (_) => const MyBorrowsScreen(isAdmin: false)),
                            );
                          },
                        ),
                      ),
                    );
                  }
                },
                icon: const Icon(Icons.check_rounded, size: 18),
                label: const Text('Xác nhận đặt thuê'),
              ),
            ],
          );
        },
      ),
    );
  }

  // Quét mã QR phiếu mượn dành riêng cho Thủ thư (Admin)
  void _showQrScannerModal() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        height: MediaQuery.of(context).size.height * 0.75,
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Column(
          children: [
            const SizedBox(height: 12),
            Container(width: 40, height: 4, decoration: BoxDecoration(color: Colors.grey.shade300, borderRadius: BorderRadius.circular(2))),
            const SizedBox(height: 12),
            const Text('Quét Mã QR Phiếu Mượn / Trả Sách (Admin)', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16.5, color: _textDark)),
            const SizedBox(height: 12),
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: MobileScanner(
                  onDetect: (capture) {
                    final List<Barcode> barcodes = capture.barcodes;
                    if (barcodes.isNotEmpty && barcodes.first.rawValue != null) {
                      final rawVal = barcodes.first.rawValue!;
                      Navigator.pop(ctx);
                      _handleScannedQrPayload(rawVal);
                    }
                  },
                ),
              ),
            ),
            const Padding(
              padding: EdgeInsets.all(16.0),
              child: Text('Đưa mã QR phiếu mượn của độc giả vào khung quét', style: TextStyle(color: _textMuted, fontSize: 13)),
            ),
          ],
        ),
      ),
    );
  }

  void _handleScannedQrPayload(String rawPayload) async {
    if (!rawPayload.contains('BORROW_ID:')) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Mã QR không hợp lệ hoặc không phải từ hệ thống MiniBook!')),
      );
      return;
    }

    try {
      final parts = rawPayload.split('|');
      String borrowId = '';
      for (final p in parts) {
        if (p.startsWith('BORROW_ID:')) borrowId = p.replaceAll('BORROW_ID:', '').trim();
      }

      if (borrowId.isEmpty) return;

      final docSnap = await FirebaseFirestore.instance.collection('borrows').doc(borrowId).get();
      if (!docSnap.exists) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Không tìm thấy phiếu mượn tương ứng trong cơ sở dữ liệu!')),
          );
        }
        return;
      }

      final record = BorrowRecord.fromMap(docSnap.data()!, docSnap.id);

      if (mounted) {
        showDialog(
          context: context,
          builder: (dlgContext) => AlertDialog(
            title: const Text('Kết Quả Quét QR Phiếu Mượn'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Sách: ${record.bookTitle}', style: const TextStyle(fontWeight: FontWeight.bold)),
                Text('Độc giả: ${record.studentName} (${record.studentId})'),
                Text('Trạng thái hiện tại: ${record.status}'),
              ],
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(dlgContext), child: const Text('Đóng')),
              if (record.status != 'Đã trả')
                FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: _brownMain),
                  onPressed: () async {
                    Navigator.pop(dlgContext);
                    final firestore = FirebaseFirestore.instance;
                    final batch = firestore.batch();
                    batch.update(firestore.collection('borrows').doc(record.id), {
                      'status': 'Đã trả',
                      'orderStatus': 'Đã trả',
                      'returnedDate': FieldValue.serverTimestamp(),
                      'confirmedBy': FirebaseAuth.instance.currentUser?.email ?? 'admin',
                    });
                    if (record.bookId.isNotEmpty) {
                      batch.set(firestore.collection('books').doc(record.bookId), {
                        'availableCopies': FieldValue.increment(1),
                      }, SetOptions(merge: true));
                    }
                    await batch.commit();

                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Đã xác nhận trả sách cho ${record.studentName} (+1 kho).'), backgroundColor: _brownMain),
                      );
                    }
                  },
                  child: const Text('Xác nhận đã nhận lại sách'),
                ),
            ],
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Lỗi xử lý quét mã QR: $e')),
        );
      }
    }
  }

  // FOOTER LIÊN HỆ DƯỚI CÙNG TRANG WEB
  Widget _buildFooter() {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 40),
      padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 24),
      decoration: const BoxDecoration(
        color: _brownDark,
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1100),
          child: Column(
            children: [
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.start,
                spacing: 40,
                runSpacing: 24,
                children: [
                  // Cột 1: Giới thiệu MiniBook
                  SizedBox(
                    width: 320,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 38,
                              height: 38,
                              padding: const EdgeInsets.all(2),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(6),
                                child: Image.asset('assets/images/logothietbididong.jpg', fit: BoxFit.contain),
                              ),
                            ),
                            const SizedBox(width: 10),
                            const Text(
                              'MiniBook!',
                              style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: Colors.white, letterSpacing: 0.5),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        const Text(
                          'Hệ thống thư viện mượn sách thông minh và tra cứu tài liệu học tập trực tuyến dành cho học sinh, sinh viên và giảng viên.',
                          style: TextStyle(fontSize: 12.5, color: Color(0xFFD7CCC8), height: 1.5),
                        ),
                      ],
                    ),
                  ),

                  // Cột 2: Thông tin liên hệ
                  SizedBox(
                    width: 380,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          '📞 THÔNG TIN LIÊN HỆ & HỖ TRỢ',
                          style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Colors.white, letterSpacing: 0.5),
                        ),
                        const SizedBox(height: 12),
                        const Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(Icons.location_on_rounded, size: 18, color: Color(0xFFFFCC80)),
                            SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Địa chỉ: Đường Phạm Hữu Lầu, Phường 6, TP. Cao Lãnh, Đồng Tháp',
                                style: TextStyle(fontSize: 12.5, color: Color(0xFFD7CCC8)),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        const Row(
                          children: [
                            Icon(Icons.phone_rounded, size: 18, color: Color(0xFFFFCC80)),
                            SizedBox(width: 8),
                            Text(
                              'Số điện thoại / Hotline: 0987.654.321',
                              style: TextStyle(fontSize: 12.5, color: Color(0xFFD7CCC8)),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        const Row(
                          children: [
                            Icon(Icons.email_rounded, size: 18, color: Color(0xFFFFCC80)),
                            SizedBox(width: 8),
                            Text(
                              'Email / Gmail: contact.minibook@gmail.com',
                              style: TextStyle(fontSize: 12.5, color: Color(0xFFD7CCC8)),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        const Row(
                          children: [
                            Icon(Icons.facebook_rounded, size: 18, color: Color(0xFFFFCC80)),
                            SizedBox(width: 8),
                            Text(
                              'Facebook: facebook.com/minibook.library',
                              style: TextStyle(fontSize: 12.5, color: Color(0xFFD7CCC8)),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              const Divider(color: Color(0xFF5D4037), height: 1),
              const SizedBox(height: 16),
              const Text(
                '© 2026 MiniBook Smart Library System. Bản quyền thuộc về MiniBook Campus.',
                style: TextStyle(fontSize: 11.5, color: Color(0xFFA1887F)),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }

  // 1. TOP HEADER
  Widget _buildTopHeader(BuildContext context, bool isWideScreen, int activeBorrowCount) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF5D4037).withValues(alpha: 0.06),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      child: Column(
        children: [
          Row(
            children: [
              // Logo & App Title
              Container(
                width: 44,
                height: 44,
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(11),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.12),
                      blurRadius: 6,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Image.asset(
                    'assets/images/logothietbididong.jpg',
                    fit: BoxFit.contain,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'MiniBook!',
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w900,
                      color: _brownDark,
                      letterSpacing: 0.5,
                    ),
                  ),
                  Text(
                    'Thư viện sách điện tử & Mượn sách trực tuyến',
                    style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
                  ),
                ],
              ),

              // THANH TÌM KIẾM ĐẶT Ở GIỮA
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 380),
                      child: SizedBox(
                        height: 38,
                        child: TextField(
                          controller: _searchController,
                          onChanged: (val) {
                            setState(() {
                              _searchQuery = val.trim();
                              _currentPage = 1;
                            });
                          },
                          style: const TextStyle(fontSize: 13),
                          decoration: InputDecoration(
                            hintText: '🔍 Tìm kiếm tên sách, tác giả...',
                            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 0),
                            suffixIcon: const Icon(Icons.search, size: 18, color: _brownMuted),
                            filled: true,
                            fillColor: _creamBg,
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(20), borderSide: const BorderSide(color: _borderBrown)),
                            enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(20), borderSide: const BorderSide(color: _borderBrown)),
                            focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(20), borderSide: const BorderSide(color: _brownMain, width: 1.5)),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),

              if (isWideScreen) ...[
                PopupMenuButton<String>(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    child: Row(
                      children: [
                        Text('Khách hàng: $_userName', style: const TextStyle(color: _textDark, fontSize: 13, fontWeight: FontWeight.w600)),
                        const Icon(Icons.arrow_drop_down, color: _textMuted),
                      ],
                    ),
                  ),
                  onSelected: (val) {
                    if (val == 'logout') {
                      FirebaseAuth.instance.signOut();
                    }
                  },
                  itemBuilder: (_) => [
                    PopupMenuItem(
                      enabled: false,
                      child: Text('MSSV/Cán bộ: $_userMssv', style: const TextStyle(fontSize: 12, color: _textMuted)),
                    ),
                    PopupMenuItem(
                      enabled: false,
                      child: Text('Vai trò: ${_isAdmin ? 'Thủ thư (Admin)' : 'Sinh viên'}', style: const TextStyle(fontSize: 12, color: _brownMain, fontWeight: FontWeight.bold)),
                    ),
                    const PopupMenuDivider(),
                    const PopupMenuItem(
                      value: 'logout',
                      child: Row(
                        children: [
                          Icon(Icons.logout, size: 18, color: Colors.redAccent),
                          SizedBox(width: 8),
                          Text('Đăng xuất'),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(width: 12),
              ],
              
              if (_isAdmin) ...[
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _brownMain,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    elevation: 2,
                    shadowColor: _brownMain.withValues(alpha: 0.3),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const MyBorrowsScreen(isAdmin: true)),
                    );
                  },
                  icon: const Icon(Icons.local_shipping_outlined, size: 18),
                  label: const Text(
                    '📦 Quản Lý Đơn Hàng',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                  ),
                ),
                const SizedBox(width: 8),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _brownLight,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    elevation: 2,
                    shadowColor: _brownLight.withValues(alpha: 0.3),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                  onPressed: () => _showCategoryManagementDialog(),
                  icon: const Icon(Icons.category_outlined, size: 18),
                  label: const Text(
                    '🏷️ Quản Lý Thể Loại',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                  ),
                ),
                const SizedBox(width: 8),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.amber.shade900,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    elevation: 2,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                  onPressed: () => showAdminComplaintsDialog(context),
                  icon: const Icon(Icons.gavel_rounded, size: 18),
                  label: const Text(
                    '⚠️ Quản Lý Khiếu Nại',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                  ),
                ),
              ] else ...[
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _brownMain,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    elevation: 2,
                    shadowColor: _brownMain.withValues(alpha: 0.3),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const MyBorrowsScreen(isAdmin: false)),
                    );
                  },
                  icon: const Icon(Icons.shopping_bag_outlined, size: 18),
                  label: Text(
                    '📦 Đơn Hàng Của Tôi (${activeBorrowCount > 0 ? activeBorrowCount : 0})',
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  // 2. CATEGORY CHIPS
  Widget _buildCategoryChips() {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Center(
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: _categories.map((cat) {
              final selected = _selectedCategory == cat;
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(8),
                    boxShadow: selected
                        ? [
                            BoxShadow(
                              color: _accentGreen.withValues(alpha: 0.25),
                              blurRadius: 8,
                              offset: const Offset(0, 3),
                            ),
                          ]
                        : [],
                  ),
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                      backgroundColor: selected ? const Color(0xFFE8F5E9) : Colors.white,
                      side: BorderSide(
                        color: selected ? _accentGreen : const Color(0xFFD7CCC8),
                        width: selected ? 1.5 : 1.0,
                      ),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                    onPressed: () {
                      setState(() {
                        _selectedCategory = cat;
                        _currentPage = 1;
                      });
                    },
                    child: Text(
                      cat,
                      style: TextStyle(
                        color: selected ? _accentGreen : _textDark,
                        fontWeight: selected ? FontWeight.bold : FontWeight.w500,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ),
      ),
    );
  }

  // 3. HERO CAROUSEL BANNER LỚN (ĐỒNG BỘ THEO MẪU BOOKSTORE HIỆN ĐẠI)
  Widget _buildHomeCarouselBanner(List<Book> books) {
    if (books.isEmpty) return const SizedBox.shrink();

    final sortedBooks = List<Book>.from(books);
    sortedBooks.sort((a, b) => b.borrowCount.compareTo(a.borrowCount));
    final hotBook = sortedBooks.first;

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 16, 16, 12),
      child: Column(
        children: [
          SizedBox(
            height: 240, // Hero Banner lớn
            child: PageView(
              controller: _bannerPageController,
              onPageChanged: (idx) => setState(() => _currentBannerIndex = idx),
              children: [
                // SLIDE 1: HERO BANNER SÁCH HOT
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFFFBF8F3), Color(0xFFF5EBE6)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF5D4037).withValues(alpha: 0.12),
                        blurRadius: 16,
                        offset: const Offset(0, 8),
                      ),
                    ],
                    border: Border.all(color: const Color(0xFFE8DCD5)),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Text(
                              'MiniBook_',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFFD84315),
                                letterSpacing: 1.0,
                              ),
                            ),
                            const SizedBox(height: 6),
                            const Text(
                              'The Best Online\nBook Shop',
                              style: TextStyle(
                                fontSize: 26,
                                fontWeight: FontWeight.w900,
                                color: _brownDark,
                                height: 1.15,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'Khám phá ngay đầu sách "${hotBook.title}" đang được thuê nhiều nhất tuần qua.',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 12.5, color: _textMuted),
                            ),
                            const SizedBox(height: 14),
                            ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: _brownMain,
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                                elevation: 2,
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                              ),
                              onPressed: () {
                                if (_isAdmin) {
                                  _showBookDialog(book: hotBook);
                                } else {
                                  _showBorrowDialog(hotBook);
                                }
                              },
                              child: const Text('MƯỢN SÁCH NGAY ➔', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5)),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 16),
                      Container(
                        width: 130,
                        height: 185,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(10),
                          color: Colors.white,
                          border: Border.all(color: Colors.white, width: 3),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.22),
                              blurRadius: 14,
                              offset: const Offset(0, 8),
                            ),
                          ],
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: _buildCoverImageWidget(hotBook.coverImage, fit: BoxFit.cover),
                      ),
                    ],
                  ),
                ),

                // SLIDE 2: HERO BANNER GIAO SÁCH TẬN NƠI
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFFF1F8E9), Color(0xFFDCEDC8)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF2E7D32).withValues(alpha: 0.12),
                        blurRadius: 16,
                        offset: const Offset(0, 8),
                      ),
                    ],
                    border: Border.all(color: const Color(0xFFC8E6C9)),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Text(
                              'Express Delivery_',
                              style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFF2E7D32), letterSpacing: 1.0),
                            ),
                            const SizedBox(height: 6),
                            const Text(
                              'Giao Sách Tận Nơi\nNội Khu Campus',
                              style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900, color: Color(0xFF1B5E20), height: 1.15),
                            ),
                            const SizedBox(height: 8),
                            const Text(
                              'Đặt mượn sách online dễ dàng, nhận sách tận phòng KTX & các Khoa trong vòng 24h.',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 12.5, color: Color(0xFF33691E)),
                            ),
                            const SizedBox(height: 14),
                            ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFF2E7D32),
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                                elevation: 2,
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                              ),
                              onPressed: () {},
                              child: const Text('XEM SÁCH MỚI ➔', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5)),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 16),
                      Container(
                        width: 130,
                        height: 130,
                        decoration: BoxDecoration(
                          color: const Color(0xFF2E7D32).withValues(alpha: 0.15),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.local_shipping_rounded, color: Color(0xFF2E7D32), size: 68),
                      ),
                    ],
                  ),
                ),

                // SLIDE 3: HERO BANNER KHO SÁCH ĐIỆN TỬ
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFFE3F2FD), Color(0xFFBBDEFB)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF0284C7).withValues(alpha: 0.12),
                        blurRadius: 16,
                        offset: const Offset(0, 8),
                      ),
                    ],
                    border: Border.all(color: const Color(0xFF90CAF9)),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Text(
                              'Smart Library_',
                              style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFF0284C7), letterSpacing: 1.0),
                            ),
                            const SizedBox(height: 6),
                            const Text(
                              'Thư Viện Sách\nPhong Phú Đa Dạng',
                              style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900, color: Color(0xFF01579B), height: 1.15),
                            ),
                            const SizedBox(height: 8),
                            const Text(
                              'Hơn 1,000+ đầu sách Kinh tế, CNTT, Ngoại ngữ, Văn học phục vụ học tập & nghiên cứu.',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 12.5, color: Color(0xFF0277BD)),
                            ),
                            const SizedBox(height: 14),
                            ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFF0284C7),
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                                elevation: 2,
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                              ),
                              onPressed: () {},
                              child: const Text('KHÁM PHÁ NGAY ➔', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5)),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 16),
                      Container(
                        width: 130,
                        height: 130,
                        decoration: BoxDecoration(
                          color: const Color(0xFF0284C7).withValues(alpha: 0.15),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.auto_stories_rounded, color: Color(0xFF0284C7), size: 68),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(3, (idx) {
              final active = _currentBannerIndex == idx;
              return AnimatedContainer(
                duration: const Duration(milliseconds: 250),
                margin: const EdgeInsets.symmetric(horizontal: 3),
                width: active ? 22 : 6,
                height: 6,
                decoration: BoxDecoration(
                  color: active ? _brownMain : _borderBrown,
                  borderRadius: BorderRadius.circular(3),
                ),
              );
            }),
          ),
        ],
      ),
    );
  }

  // Hộp thoại Xem Chi Tiết Đầu Sách (Dành riêng cho Độc Giả / Người Dùng)
  void _showBookDetailDialog(Book book) {
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            const Icon(Icons.menu_book_rounded, color: _brownMain),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Chi Tiết Đầu Sách',
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17, color: _textDark),
              ),
            ),
          ],
        ),
        content: SingleChildScrollView(
          child: SizedBox(
            width: 480,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: _creamBg,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: _borderBrown),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 100,
                        height: 140,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(8),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.1),
                              blurRadius: 6,
                              offset: const Offset(0, 3),
                            ),
                          ],
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: _buildCoverImageWidget(book.coverImage, fit: BoxFit.cover),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              book.title,
                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: _textDark),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              '✍️ Tác giả: ${book.author}',
                              style: const TextStyle(fontSize: 13, color: _brownDark, fontWeight: FontWeight.w600),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              '💰 Giá thuê: ${_currencyFormat.format(book.pricePerDay)} / 1 ngày',
                              style: const TextStyle(fontSize: 13, color: _brownMain, fontWeight: FontWeight.bold),
                            ),
                            const SizedBox(height: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                color: book.availableCopies > 0 ? const Color(0xFFE8F5E9) : const Color(0xFFFFEBEE),
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(color: book.availableCopies > 0 ? const Color(0xFFA5D6A7) : const Color(0xFFEF9A9A)),
                              ),
                              child: Text(
                                book.availableCopies > 0 ? '📦 Còn lại trong kho: ${book.availableCopies} cuốn' : '❌ Tạm thời hết sách',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                  color: book.availableCopies > 0 ? const Color(0xFF2E7D32) : const Color(0xFFC62828),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),

                const Text('🏷️ Thể loại sách:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5, color: _textDark)),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: book.categories.map((cat) {
                    return Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: _brownSoft,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: _borderBrown),
                      ),
                      child: Text(
                        cat,
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: _brownDark),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 14),

                const Text('📝 Mô tả nội dung sách:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5, color: _textDark)),
                const SizedBox(height: 6),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: _borderBrown),
                  ),
                  child: Text(
                    book.description.trim().isNotEmpty ? book.description : 'Chưa có thông tin mô tả chi tiết cho đầu sách này.',
                    style: const TextStyle(fontSize: 13, color: _textDark, height: 1.5),
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Đóng', style: TextStyle(color: _textMuted)),
          ),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: _brownMain,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            onPressed: () {
              Navigator.pop(dialogContext);
              _showBorrowDialog(book);
            },
            icon: const Icon(Icons.add_shopping_cart_rounded, size: 16),
            label: const Text('Thuê Sách Này'),
          ),
        ],
      ),
    );
  }

  // 4. BOOK CARD WIDGET VỚI HIỆU ỨNG ĐỔ BÓNG NỔI 3D SANG TRỌNG
  Widget _buildBookCard(Book book) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF5D4037).withValues(alpha: 0.08),
            blurRadius: 14,
            spreadRadius: 1,
            offset: const Offset(0, 6),
          ),
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
        border: Border.all(color: _borderBrown.withValues(alpha: 0.7)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: Stack(
                children: [
                  Center(
                    child: Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(6),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.08),
                            blurRadius: 6,
                            offset: const Offset(0, 3),
                          ),
                        ],
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: _buildCoverImageWidget(book.coverImage, fit: BoxFit.contain),
                    ),
                  ),
                  if (book.borrowCount > 0)
                    Positioned(
                      top: 4,
                      left: 4,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFF6F00),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: const Text(
                          'HOT',
                          style: TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.bold),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Text(
              book.title,
              maxLines: 2,
              textAlign: TextAlign.center,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: _textDark,
                height: 1.25,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '${_currencyFormat.format(book.pricePerDay)}/ngày  •  Còn ${book.availableCopies} cuốn',
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: _brownMain,
              ),
            ),
            const SizedBox(height: 10),

            if (_isAdmin) ...[
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  side: const BorderSide(color: _borderBrown),
                  backgroundColor: _brownSoft,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  minimumSize: const Size(double.infinity, 32),
                ),
                onPressed: () => _showBookDialog(book: book),
                icon: const Icon(Icons.edit_note_rounded, size: 16, color: _brownDark),
                label: const Text(
                  'Sửa thông tin',
                  style: TextStyle(color: _brownDark, fontSize: 12, fontWeight: FontWeight.w600),
                ),
              ),
              const SizedBox(height: 4),
              InkWell(
                onTap: () => _confirmDeleteBook(book),
                child: const Padding(
                  padding: EdgeInsets.symmetric(vertical: 2),
                  child: Text('Xóa sách', style: TextStyle(color: Colors.redAccent, fontSize: 11, fontWeight: FontWeight.bold)),
                ),
              ),
            ] else ...[
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
                        side: const BorderSide(color: _borderBrown),
                        backgroundColor: _brownSoft,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                        minimumSize: const Size(0, 34),
                      ),
                      onPressed: () => _showBookDetailDialog(book),
                      icon: const Icon(Icons.visibility_outlined, size: 15, color: _brownDark),
                      label: const Text(
                        'Xem Sách',
                        style: TextStyle(color: _brownDark, fontSize: 11.5, fontWeight: FontWeight.bold),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
                        backgroundColor: _brownMain,
                        foregroundColor: Colors.white,
                        elevation: 1,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                        minimumSize: const Size(0, 34),
                      ),
                      onPressed: () => _showBorrowDialog(book),
                      icon: const Icon(Icons.add_shopping_cart_rounded, size: 15),
                      label: const Text(
                        'Thuê Sách',
                        style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  // 5. PAGINATION CONTROL [1] [2] [»]
  Widget _buildPaginationBar(int totalPages) {
    if (totalPages <= 1) return const SizedBox(height: 20);

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 20),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (int i = 1; i <= totalPages; i++) ...[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 3),
              child: InkWell(
                onTap: () => setState(() => _currentPage = i),
                child: Container(
                  width: 32,
                  height: 32,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: _currentPage == i ? const Color(0xFF42A5F5) : Colors.white,
                    border: Border.all(
                      color: _currentPage == i ? const Color(0xFF42A5F5) : const Color(0xFFE0E0E0),
                    ),
                    borderRadius: BorderRadius.circular(6),
                    boxShadow: _currentPage == i
                        ? [
                            BoxShadow(
                              color: const Color(0xFF42A5F5).withValues(alpha: 0.3),
                              blurRadius: 6,
                              offset: const Offset(0, 2),
                            ),
                          ]
                        : [],
                  ),
                  child: Text(
                    '$i',
                    style: TextStyle(
                      color: _currentPage == i ? Colors.white : Colors.grey.shade700,
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                    ),
                  ),
                ),
              ),
            ),
          ],
          if (_currentPage < totalPages) ...[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 3),
              child: InkWell(
                onTap: () => setState(() => _currentPage++),
                child: Container(
                  width: 32,
                  height: 32,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    border: Border.all(color: const Color(0xFFE0E0E0)),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    '»',
                    style: TextStyle(
                      color: Colors.grey.shade700,
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final mediaWidth = MediaQuery.of(context).size.width;
    final isWideScreen = mediaWidth > 800;
    final crossAxisCount = isWideScreen ? 4 : 2;

    final user = FirebaseAuth.instance.currentUser;
    final borrowsStream = (! _isAdmin && user != null)
        ? FirebaseFirestore.instance.collection('borrows').where('userId', isEqualTo: user.uid).snapshots()
        : null;

    return StreamBuilder<QuerySnapshot>(
      stream: borrowsStream,
      builder: (context, borrowSnap) {
        int activeBorrowCount = 0;
        if (borrowSnap.hasData) {
          for (final doc in borrowSnap.data!.docs) {
            final data = doc.data() as Map<String, dynamic>;
            final status = (data['status'] ?? '').toString().toLowerCase();
            if (status != 'đã trả' && status != 'returned') {
              activeBorrowCount++;
            }
          }
        }

        return Scaffold(
          backgroundColor: _creamBg,
          floatingActionButton: _isAdmin
              ? FloatingActionButton.extended(
                  heroTag: 'add_fab',
                  onPressed: () => _showBookDialog(),
                  backgroundColor: _brownMain,
                  foregroundColor: Colors.white,
                  icon: const Icon(Icons.add),
                  label: const Text('Thêm Sách'),
                )
              : null,
          body: Column(
            children: [
              // 1. Top Header Bar
              _buildTopHeader(context, isWideScreen, activeBorrowCount),
              const Divider(height: 1, color: _borderBrown),

              // 2. Category Filter Chips
              _buildCategoryChips(),
              const Divider(height: 1, color: _borderBrown),

              // 3. Body Content (Grid + Banner + Pagination)
              Expanded(
                child: StreamBuilder<QuerySnapshot>(
                  stream: FirebaseFirestore.instance.collection('books').snapshots(),
                  builder: (context, snapshot) {
                    if (snapshot.hasError) {
                      return Center(child: Text('Lỗi tải dữ liệu: ${snapshot.error}'));
                    }

                    if (snapshot.connectionState == ConnectionState.waiting) {
                      return const Center(child: CircularProgressIndicator(color: _brownMain));
                    }

                    final allBooks = snapshot.data!.docs
                        .map((doc) => Book.fromMap(doc.data() as Map<String, dynamic>, doc.id))
                        .toList();

                    // Lọc sách theo từ khóa tìm kiếm và Thể loại
                    final filteredBooks = allBooks.where((book) {
                      final matchesSearch = book.title.toLowerCase().contains(_searchQuery.toLowerCase()) ||
                          book.author.toLowerCase().contains(_searchQuery.toLowerCase());
                      final matchesCategory = _selectedCategory == 'Tất cả' ||
                          book.category.toLowerCase().contains(_selectedCategory.toLowerCase());
                      return matchesSearch && matchesCategory;
                    }).toList();

                    // Tính toán Phân Trang (Tối đa 8 đầu sách / trang)
                    final totalBooks = filteredBooks.length;
                    final totalPages = (totalBooks / _itemsPerPage).ceil();

                    final safeCurrentPage = _currentPage > totalPages && totalPages > 0 ? totalPages : _currentPage;
                    final startIndex = (safeCurrentPage - 1) * _itemsPerPage;
                    final endIndex = min(startIndex + _itemsPerPage, totalBooks);

                    final pageBooks = (totalBooks > 0 && startIndex < totalBooks)
                        ? filteredBooks.sublist(startIndex, endIndex)
                        : <Book>[];

                    return SingleChildScrollView(
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 1100),
                          child: Column(
                            children: [
                              // CAROUSEL HERO BANNER LỚN
                              _buildHomeCarouselBanner(allBooks),

                              if (pageBooks.isEmpty)
                                const Padding(
                                  padding: EdgeInsets.symmetric(vertical: 60),
                                  child: Text('Không tìm thấy đầu sách phù hợp.', style: TextStyle(color: _textMuted)),
                                )
                              else
                                Padding(
                                  padding: const EdgeInsets.all(16),
                                  child: GridView.builder(
                                    shrinkWrap: true,
                                    physics: const NeverScrollableScrollPhysics(),
                                    itemCount: pageBooks.length,
                                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                                      crossAxisCount: crossAxisCount,
                                      childAspectRatio: 0.65,
                                      crossAxisSpacing: 16,
                                      mainAxisSpacing: 16,
                                    ),
                                    itemBuilder: (context, index) => _buildBookCard(pageBooks[index]),
                                  ),
                                ),

                              // Phân Trang [1] [2] [»]
                              _buildPaginationBar(totalPages),

                              // Footer
                              _buildFooter(),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
