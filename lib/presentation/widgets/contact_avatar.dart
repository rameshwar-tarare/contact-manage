import 'package:flutter/material.dart';

import '../../core/utils/validators.dart';

class ContactAvatar extends StatelessWidget {
  const ContactAvatar({
    super.key,
    required this.fullName,
    this.imageUrl = '',
    this.radius = 24,
  });

  final String fullName;
  final String imageUrl;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final initials = ContactValidators.extractInitials(fullName);
    final trimmedUrl = imageUrl.trim();
    final size = radius * 2;

    Widget fallback() {
      return Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: scheme.primaryContainer,
          shape: BoxShape.circle,
        ),
        child: Text(
          initials,
          style: TextStyle(
            color: scheme.onPrimaryContainer,
            fontWeight: FontWeight.w600,
            fontSize: radius * 0.68,
          ),
        ),
      );
    }

    if (trimmedUrl.isEmpty) {
      return fallback();
    }

    return ClipOval(
      child: Image.network(
        trimmedUrl,
        width: size,
        height: size,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => fallback(),
        loadingBuilder: (context, child, loadingProgress) {
          if (loadingProgress == null) return child;
          return fallback();
        },
      ),
    );
  }
}
