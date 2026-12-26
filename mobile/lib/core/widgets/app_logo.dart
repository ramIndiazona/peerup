import 'package:flutter/material.dart';
import 'package:peerup/core/config/app_images.dart';
import '../theme/app_colors.dart';

class AppLogo extends StatelessWidget {
  const AppLogo({super.key, this.size = 102});

  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 150,
      height: 150,
      child: Image.asset(AppImages.appLogo, fit: BoxFit.cover),
    );
  }
}
