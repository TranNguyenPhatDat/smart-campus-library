class Book {
  final String id;
  final String title;
  final String author;
  final String category; // Chuỗi hiển thị (ví dụ: "Văn học, Tâm lí")
  final List<String> categories; // Danh sách thể loại
  final String location;
  final int availableCopies;
  final String description;
  final String coverImage;
  final int borrowCount;
  final int pricePerDay; // Giá thuê theo ngày (VNĐ)

  Book({
    required this.id,
    required this.title,
    required this.author,
    required this.category,
    List<String>? categories,
    required this.location,
    required this.availableCopies,
    this.description = '',
    this.coverImage = '',
    this.borrowCount = 0,
    this.pricePerDay = 5000,
  }) : categories = categories ??
            (category.isNotEmpty
                ? category.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList()
                : ['Khác']);

  factory Book.fromMap(Map<String, dynamic> data, String documentId) {
    final rawCopies = data['availableCopies'];
    int copies = 0;
    if (rawCopies is num) {
      copies = rawCopies.toInt();
    } else if (rawCopies != null) {
      copies = int.tryParse(rawCopies.toString()) ?? 0;
    }

    final rawBorrowCount = data['borrowCount'];
    int count = 0;
    if (rawBorrowCount is num) {
      count = rawBorrowCount.toInt();
    } else if (rawBorrowCount != null) {
      count = int.tryParse(rawBorrowCount.toString()) ?? 0;
    }

    final rawPrice = data['pricePerDay'];
    int price = 5000;
    if (rawPrice is num) {
      price = rawPrice.toInt();
    } else if (rawPrice != null) {
      price = int.tryParse(rawPrice.toString()) ?? 5000;
    }

    List<String> parsedCategories = [];
    if (data['categories'] is List) {
      parsedCategories = (data['categories'] as List)
          .map((e) => e.toString().trim())
          .where((e) => e.isNotEmpty)
          .toList();
    }

    final categoryStr = data['category']?.toString() ?? 'Khác';
    if (parsedCategories.isEmpty) {
      parsedCategories = categoryStr
          .split(',')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();
    }
    if (parsedCategories.isEmpty) {
      parsedCategories = ['Khác'];
    }

    return Book(
      id: documentId,
      title: data['title']?.toString() ?? '',
      author: data['author']?.toString() ?? '',
      category: parsedCategories.join(', '),
      categories: parsedCategories,
      location: data['location']?.toString() ?? '',
      availableCopies: copies,
      description: data['description']?.toString() ?? '',
      coverImage: data['coverImage']?.toString() ?? '',
      borrowCount: count,
      pricePerDay: price,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'title': title,
      'author': author,
      'category': categories.join(', '),
      'categories': categories,
      'location': location,
      'availableCopies': availableCopies,
      'description': description,
      'coverImage': coverImage,
      'borrowCount': borrowCount,
      'pricePerDay': pricePerDay,
    };
  }
}
