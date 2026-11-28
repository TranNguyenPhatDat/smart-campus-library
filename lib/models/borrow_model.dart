import 'package:cloud_firestore/cloud_firestore.dart';

class BorrowRecord {
  final String id;
  final String userId;
  final String bookId;
  final String bookTitle;
  final String studentName;
  final String studentId;
  final DateTime borrowDate;
  final DateTime dueDate;
  final String status;

  // Pricing, Late Fee & Payment Fields
  final int pricePerDay;
  final int rentalDays;
  final int totalRentalFee;
  final int lateFeePerDay;
  final bool isPaid;
  final String paymentMethod;
  final DateTime? paidAt;

  // Delivery & Order Status Fields
  final String receiverName;
  final String receiverPhone;
  final String deliveryAddress;
  final String orderStatus; // 'Đã tiếp nhận', 'Đã bàn giao DVVC', 'Đã giao', 'Đã trả'

  BorrowRecord({
    required this.id,
    required this.userId,
    required this.bookId,
    required this.bookTitle,
    required this.studentName,
    required this.studentId,
    required this.borrowDate,
    required this.dueDate,
    required this.status,
    this.pricePerDay = 5000,
    this.rentalDays = 7,
    this.totalRentalFee = 35000,
    this.lateFeePerDay = 10000,
    this.isPaid = false,
    this.paymentMethod = 'Chưa thanh toán',
    this.paidAt,
    this.receiverName = '',
    this.receiverPhone = '',
    this.deliveryAddress = '',
    this.orderStatus = 'Đã tiếp nhận',
  });

  // Tính số ngày trễ hạn
  int calculateOverdueDays([DateTime? checkDate]) {
    final now = checkDate ?? DateTime.now();
    if (now.isAfter(dueDate)) {
      return now.difference(dueDate).inDays;
    }
    return 0;
  }

  // Tính phí phạt trễ hạn
  int calculateLateFee([DateTime? checkDate]) {
    return calculateOverdueDays(checkDate) * lateFeePerDay;
  }

  // Tính tổng số tiền (Tiền thuê + Phí phạt trễ)
  int calculateTotalAmount([DateTime? checkDate]) {
    return totalRentalFee + calculateLateFee(checkDate);
  }

  factory BorrowRecord.fromMap(Map<String, dynamic> data, String documentId) {
    DateTime parseDate(dynamic val) {
      if (val is Timestamp) return val.toDate();
      if (val is DateTime) return val;
      if (val is int) return DateTime.fromMillisecondsSinceEpoch(val);
      if (val is String) return DateTime.tryParse(val) ?? DateTime.now();
      return DateTime.now();
    }

    int parseInt(dynamic val, int defaultValue) {
      if (val is num) return val.toInt();
      if (val != null) return int.tryParse(val.toString()) ?? defaultValue;
      return defaultValue;
    }

    final price = parseInt(data['pricePerDay'], 5000);
    final days = parseInt(data['rentalDays'], 7);
    final calculatedFee = price * days;
    final totalFee = parseInt(data['totalRentalFee'], calculatedFee);
    final lateFeeRate = parseInt(data['lateFeePerDay'], 10000);

    final statusVal = data['status']?.toString() ?? 'Đang mượn';
    String defaultOrderStatus = 'Đã tiếp nhận';
    if (statusVal == 'Đã trả' || statusVal == 'returned') {
      defaultOrderStatus = 'Đã trả';
    }

    final rName = data['receiverName']?.toString() ?? data['studentName']?.toString() ?? '';

    return BorrowRecord(
      id: documentId,
      userId: data['userId']?.toString() ?? '',
      bookId: data['bookId']?.toString() ?? '',
      bookTitle: data['bookTitle']?.toString() ?? '',
      studentName: data['studentName']?.toString() ?? '',
      studentId: data['studentId']?.toString() ?? '',
      borrowDate: parseDate(data['borrowDate']),
      dueDate: parseDate(data['dueDate']),
      status: statusVal,
      pricePerDay: price,
      rentalDays: days,
      totalRentalFee: totalFee,
      lateFeePerDay: lateFeeRate,
      isPaid: data['isPaid'] == true,
      paymentMethod: data['paymentMethod']?.toString() ?? 'Chưa thanh toán',
      paidAt: data['paidAt'] != null ? parseDate(data['paidAt']) : null,
      receiverName: rName,
      receiverPhone: data['receiverPhone']?.toString() ?? '',
      deliveryAddress: data['deliveryAddress']?.toString() ?? '',
      orderStatus: data['orderStatus']?.toString() ?? defaultOrderStatus,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'userId': userId,
      'bookId': bookId,
      'bookTitle': bookTitle,
      'studentName': studentName,
      'studentId': studentId,
      'borrowDate': Timestamp.fromDate(borrowDate),
      'dueDate': Timestamp.fromDate(dueDate),
      'status': status,
      'pricePerDay': pricePerDay,
      'rentalDays': rentalDays,
      'totalRentalFee': totalRentalFee,
      'lateFeePerDay': lateFeePerDay,
      'isPaid': isPaid,
      'paymentMethod': paymentMethod,
      'paidAt': paidAt != null ? Timestamp.fromDate(paidAt!) : null,
      'receiverName': receiverName,
      'receiverPhone': receiverPhone,
      'deliveryAddress': deliveryAddress,
      'orderStatus': orderStatus,
    };
  }
}
