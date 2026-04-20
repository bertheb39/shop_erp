class AppFormatters {
  /// Ajoute des espaces pour séparer les milliers (ex: 1 450 000)
  /// Gère automatiquement les nombres négatifs.
  static String formatAmount(num amount) {
    bool isNegative = amount < 0;
    String str = amount.abs().toStringAsFixed(0);
    String result = '';
    
    for (int i = 0; i < str.length; i++) {
      if (i > 0 && (str.length - i) % 3 == 0) {
        result += ' '; // Ajoute un espace
      }
      result += str[i];
    }
    
    return isNegative ? '-$result' : result;
  }
}