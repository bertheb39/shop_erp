import 'package:flutter/material.dart';

/// Un widget d'animation "Ultra-Moderne" qui fait glisser et apparaître 
/// son enfant en fondu. Idéal pour le chargement des listes ou des cartes.
class FadeSlideIn extends StatefulWidget {
  final Widget child;
  final int delayMs;
  final Offset beginOffset;

  const FadeSlideIn({
    super.key,
    required this.child,
    this.delayMs = 0,
    this.beginOffset = const Offset(0, 0.06),
  });

  @override
  State<FadeSlideIn> createState() => _FadeSlideInState();
}

class _FadeSlideInState extends State<FadeSlideIn> with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  late Animation<double> _opacity;
  late Animation<Offset> _slide;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 380),
    );
    
    _opacity = CurvedAnimation(parent: _ctrl, curve: Curves.easeOut);
    _slide = Tween(begin: widget.beginOffset, end: Offset.zero)
        .animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeOutCubic));

    if (widget.delayMs == 0) {
      _ctrl.forward();
    } else {
      Future.delayed(Duration(milliseconds: widget.delayMs), () {
        if (mounted) _ctrl.forward();
      });
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _opacity,
      child: SlideTransition(
        position: _slide, 
        child: widget.child,
      ),
    );
  }
}

/// Un compteur animé pour les chiffres clés (KPIs) du Tableau de Bord.
/// Fait défiler le nombre de 0 jusqu'à la valeur cible de manière fluide.
class AnimatedCounter extends StatelessWidget {
  final double value;
  final String prefix;
  final String suffix;
  final TextStyle? style;
  final Duration duration;

  const AnimatedCounter({
    super.key,
    required this.value,
    this.prefix = '',
    this.suffix = '',
    this.style,
    this.duration = const Duration(milliseconds: 1200),
  });

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: value),
      duration: duration,
      curve: Curves.easeOutCubic,
      builder: (_, v, __) {
        String formatted = _format(v);
        // Ajout d'un espace automatique avant le suffixe s'il existe (ex: " FCFA")
        String finalSuffix = suffix.isNotEmpty ? ' $suffix' : '';
        return Text('$prefix$formatted$finalSuffix', style: style);
      },
    );
  }

  /// Formateur ultra-léger et rapide pour insérer les espaces des milliers 
  /// pendant l'animation à 60 FPS (images par seconde).
  String _format(double v) {
    String str = v.toStringAsFixed(0);
    String result = '';
    for (int i = 0; i < str.length; i++) {
      if (i > 0 && (str.length - i) % 3 == 0) result += ' ';
      result += str[i];
    }
    return result;
  }
}