/// Exness tradeable symbols and Hyperliquid / Coinglass aliases.
class ExnessPairs {
  ExnessPairs._();

  static const Map<String, String> alias = {
    'GOLD': 'XAUUSD',
    'XAU': 'XAUUSD',
    'XAUUSD': 'XAUUSD',
    'SILVER': 'XAGUSD',
    'XAG': 'XAGUSD',
    'XAGUSD': 'XAGUSD',
    'XYZ:GOLD': 'XAUUSD',
    'XYZ:SILVER': 'XAGUSD',
    'SP500': 'US500',
    'US500': 'US500',
    'SPX': 'US500',
    'NASDAQ': 'USTEC',
    'NAS100': 'USTEC',
    'NDX': 'USTEC',
    'US100': 'USTEC',
    'USTEC': 'USTEC',
    'DJI': 'US30',
    'DJ30': 'US30',
    'US30': 'US30',
    'DOW': 'US30',
    'JP225': 'JP225',
    'NI225': 'JP225',
    'NIKKEI': 'JP225',
    'HK50': 'HK50',
    'UK100': 'UK100',
    'FTSE': 'UK100',
    'DE30': 'DE30',
    'DAX': 'DE30',
    'GER40': 'DE30',
    'FR40': 'FR40',
    'AUS200': 'AUS200',
    'STOXX50': 'STOXX50',
    'CL': 'USOIL',
    'WTI': 'USOIL',
    'USOIL': 'USOIL',
    'OIL': 'USOIL',
    'CRUDE': 'USOIL',
    'BRENTOIL': 'UKOIL',
    'BRENT': 'UKOIL',
    'UKOIL': 'UKOIL',
    'NATGAS': 'XNGUSD',
    'NG': 'XNGUSD',
    'COPPER': 'XCUUSD',
    'PLATINUM': 'XPTUSD',
    'XPT': 'XPTUSD',
    'PALLADIUM': 'XPDUSD',
    'XPD': 'XPDUSD',
    'EUR': 'EURUSD',
    'GBP': 'GBPUSD',
    'JPY': 'USDJPY',
    'AUD': 'AUDUSD',
    'NZD': 'NZDUSD',
    'CAD': 'USDCAD',
    'CHF': 'USDCHF',
    'BTC': 'BTCUSD',
    'BITCOIN': 'BTCUSD',
    'BTCUSD': 'BTCUSD',
    'ETH': 'ETHUSD',
    'ETHUSD': 'ETHUSD',
  };

  static const Set<String> stocks = {
    'AAPL', 'ABBV', 'ABT', 'ADBE', 'ADP', 'AMD', 'AMGN', 'AMT', 'AMZN', 'ANT',
    'AVGO', 'BA', 'BABA', 'BAC', 'BEKE', 'BIDU', 'BIIB', 'BILI', 'BMY',
    'C', 'CHTR', 'CMCSA', 'CME', 'COST', 'CSCO', 'CSX', 'CVS',
    'EBAY', 'EDU', 'EQIX', 'F', 'FTNT', 'FUTU',
    'GILD', 'GOOGL', 'HD', 'IBM', 'INTC', 'INTU', 'ISRG',
    'JD', 'JNJ', 'JPM', 'KO', 'LI', 'LIN', 'LLY', 'LMT',
    'MA', 'MCD', 'MDLZ', 'META', 'MMM', 'MO', 'MRK', 'MS', 'MSFT',
    'NFLX', 'NIO', 'NKE', 'NTES', 'NVDA', 'ORCL',
    'PDD', 'PEP', 'PFE', 'PG', 'PM', 'PYPL',
    'REGN', 'SBUX', 'SPCX', 'T', 'TAL', 'TME', 'TMO', 'TMUS', 'TSLA', 'TSM',
    'UNH', 'UPS', 'V', 'VIPS', 'VRTX', 'VZ', 'WFC', 'WMT', 'XOM', 'XPEV', 'YUMC',
    'ZTO',
  };

  static const List<String> focusPairs = [
    'XAUUSD',
    'XAGUSD',
    'BTCUSD',
    'ETHUSD',
    'US500',
    'USTEC',
    'US30',
    'USOIL',
    'EURUSD',
    'GBPUSD',
  ];

  static String? of(String? coin) {
    if (coin == null || coin.isEmpty) return null;
    var name = coin.trim();
    if (name.startsWith('@')) name = name.substring(1);
    if (name.contains(':')) name = name.split(':').last;
    final key = name.toUpperCase();
    if (alias.containsKey(key)) return alias[key];
    if (stocks.contains(key)) return key;
    if (key.endsWith('USD') && key.length >= 6) return key;
    return null;
  }

  static bool isExness(String? coin) => of(coin) != null;

  static String label(String pair) {
    switch (pair) {
      case 'XAUUSD':
        return 'Gold';
      case 'XAGUSD':
        return 'Silver';
      case 'BTCUSD':
        return 'Bitcoin';
      case 'ETHUSD':
        return 'Ethereum';
      case 'US500':
        return 'S&P 500';
      case 'USTEC':
        return 'Nasdaq';
      case 'US30':
        return 'Dow';
      case 'USOIL':
        return 'WTI Oil';
      case 'UKOIL':
        return 'Brent';
      default:
        return pair;
    }
  }
}
