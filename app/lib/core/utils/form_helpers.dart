import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Builds an [InputDecoration] whose label displays a red `*` for required fields.
InputDecoration requiredInputDecoration(
  String label, {
  String? hintText,
  Widget? prefixIcon,
  Widget? suffixIcon,
}) {
  return InputDecoration(
    hintText: hintText,
    prefixIcon: prefixIcon,
    suffixIcon: suffixIcon,
    label: Text.rich(
      TextSpan(
        text: label,
        children: const [
          TextSpan(
            text: ' *',
            style: TextStyle(
              color: Color(0xFFDC2626),
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    ),
  );
}

TextInputFormatter decimalInputFormatter({int decimals = 2}) {
  return FilteringTextInputFormatter.allow(
    RegExp('^\\d*\\.?\\d{0,$decimals}'),
  );
}

String? validateRequired(String? value, String fieldName) {
  if (value == null || value.trim().isEmpty) {
    return '$fieldName is required';
  }
  return null;
}

String? validatePositiveNumber(String? value, String fieldName) {
  if (value == null || value.trim().isEmpty) {
    return '$fieldName is required';
  }
  final parsed = double.tryParse(value.trim());
  if (parsed == null || parsed <= 0) {
    return 'Enter a valid $fieldName greater than 0';
  }
  return null;
}

String? validateNonNegativeNumber(String? value, String fieldName) {
  if (value == null || value.trim().isEmpty) return null;
  final parsed = double.tryParse(value.trim());
  if (parsed == null || parsed < 0) {
    return 'Enter a valid $fieldName (0 or more)';
  }
  return null;
}

String? validateMaxAmount(String? value, double maxAmount, String fieldName) {
  final base = validatePositiveNumber(value, fieldName);
  if (base != null) return base;
  final parsed = double.parse(value!.trim());
  if (parsed > maxAmount + 0.001) {
    return 'Max allowed: ${maxAmount.toStringAsFixed(2)}';
  }
  return null;
}

String? validateEmailOptional(String? value) {
  if (value == null || value.trim().isEmpty) return null;
  final emailRegex = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
  if (!emailRegex.hasMatch(value.trim())) {
    return 'Enter a valid email address';
  }
  return null;
}

String? validatePhoneOptional(String? value) {
  if (value == null || value.trim().isEmpty) return null;
  final digits = value.replaceAll(RegExp(r'\D'), '');
  if (digits.length < 10) {
    return 'Enter at least 10 digits';
  }
  return null;
}

/// Formats fractional quantities (shares, SIP units, gold grams) without truncating SIP decimals.
String formatQuantity(num value) {
  final fixed = value.toStringAsFixed(4);
  return fixed.replaceFirst(RegExp(r'\.?0+$'), '');
}

/// Converts database, RPC, and runtime errors into safe, user-friendly text
/// without ever exposing table, column, constraint, or procedure names.
String friendlyErrorMessage(Object error) {
  if (error is PostgrestException) {
    final msg = error.message;
    final lower = '${error.message} ${error.details ?? ''}'.toLowerCase();

    if (error.code == '23505') {
      if (lower.contains('username')) {
        return 'This username is already taken. Please sign in or choose another.';
      }
      if (lower.contains('email')) {
        return 'This email is already registered. Please sign in or use another.';
      }
      return 'This record already exists.';
    }
    if (error.code == '23503') {
      return 'This item is linked to other records and cannot be removed.';
    }
    if (error.code == '23514') {
      return 'Please check your entered values and try again.';
    }

    if (msg.startsWith('UNAUTHORIZED:')) {
      final clean = msg.substring('UNAUTHORIZED:'.length).trim();
      if (clean.toLowerCase().contains('token')) {
        return 'Your session has expired. Please sign in again.';
      }
      return clean.isNotEmpty ? clean : 'Authentication failed. Please sign in again.';
    }
    if (msg.startsWith('VALIDATION:')) {
      final clean = msg.substring('VALIDATION:'.length).trim();
      return clean.isNotEmpty ? clean : 'Please check your input and try again.';
    }
    if (msg.startsWith('NOT_FOUND:')) {
      return 'The requested item could not be found.';
    }

    return 'Something went wrong. Please try again.';
  }

  if (error is ArgumentError) {
    return error.message?.toString() ?? 'Please check your input and try again.';
  }

  final raw = error.toString().toLowerCase();
  if (raw.contains('socketexception') ||
      raw.contains('failed host lookup') ||
      raw.contains('clientexception') ||
      raw.contains('network')) {
    return 'Network error. Please check your internet connection.';
  }
  if (raw.contains('postgrestexception') ||
      raw.contains('pr_') ||
      raw.contains('sec_') ||
      raw.contains('acc_') ||
      raw.contains('txn_') ||
      raw.contains('ldg_') ||
      raw.contains('inv_') ||
      raw.contains('trp_') ||
      raw.contains('constraint') ||
      raw.contains('column') ||
      raw.contains('function')) {
    return 'Something went wrong. Please try again.';
  }

  return error is StateError
      ? error.message
      : 'Something went wrong. Please try again.';
}

void showAppSnackBar(
  BuildContext context,
  String message, {
  bool isError = false,
}) {
  if (!context.mounted) return;
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(
          message,
          style: isError ? const TextStyle(color: Colors.white) : null,
        ),
        behavior: SnackBarBehavior.floating,
        backgroundColor: isError ? const Color(0xFFDC2626) : null,
      ),
    );
}
