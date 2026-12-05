/// Only symbols commonly listed on Exness (forex, metals, energy, indices, stocks).
/// No crypto alts like XRP / DOGE / SOL.
class ExnessPairs {
  ExnessPairs._();

  static const Map<String, String> alias = {
    // Metals
    'GOLD': 'XAUUSD',
    'XAU': 'XAUUSD',
    'XAUUSD': 'XAUUSD',
    'GLDMINE': 'XAUUSD',
    'GOLDJM': 'XAUUSD',
    'SILVER': 'XAGUSD',
    'XAG': 'XAGUSD',
    'XAGUSD': 'XAGUSD',
    'SILVERJM': 'XAGUSD',
    'PLATINUM': 'XPTUSD',
    'XPT': 'XPTUSD',
    'XPTUSD': 'XPTUSD',
    'PALLADIUM': 'XPDUSD',
    'XPD': 'XPDUSD',
    'XPDUSD': 'XPDUSD',
    'COPPER': 'XCUUSD',
    'XCU': 'XCUUSD',
    'XCUUSD': 'XCUUSD',

    // Indices
    'SP500': 'US500',
    'US500': 'US500',
    'USA500': 'US500',
    'SPX': 'US500',
    'NASDAQ': 'USTEC',
    'NAS100': 'USTEC',
    'NDX': 'USTEC',
    'US100': 'USTEC',
    'USTEC': 'USTEC',
    'USTECH': 'USTEC',
    'USA100': 'USTEC',
    'XYZ100': 'USTEC',
    'DJI': 'US30',
    'DJ30': 'US30',
    'US30': 'US30',
    'DOW': 'US30',
    'YM': 'US30',
    'JP225': 'JP225',
    'JPN225': 'JP225',
    'NI225': 'JP225',
    'NIKKEI': 'JP225',
    'HK50': 'HK50',
    'HKG50': 'HK50',
    'UK100': 'UK100',
    'FTSE': 'UK100',
    'DE30': 'DE40',
    'DE40': 'DE40',
    'DAX': 'DE40',
    'GER40': 'DE40',
    'FR40': 'FR40',
    'CAC': 'FR40',
    'AUS200': 'AUS200',
    'AU200': 'AUS200',
    'STOXX50': 'STOXX50',
    'EU50': 'STOXX50',
    'SMALL2000': 'US2000',
    'RUT': 'US2000',
    'US2000': 'US2000',
    'NIFTY': 'INDIA50',
    'INDIA50': 'INDIA50',
    'VIX': 'VIX',

    // Energy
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
    'XNGUSD': 'XNGUSD',

    // FX
    'EUR': 'EURUSD',
    'EURUSD': 'EURUSD',
    'GBP': 'GBPUSD',
    'GBPUSD': 'GBPUSD',
    'JPY': 'USDJPY',
    'USDJPY': 'USDJPY',
    'AUD': 'AUDUSD',
    'AUDUSD': 'AUDUSD',
    'NZD': 'NZDUSD',
    'NZDUSD': 'NZDUSD',
    'CAD': 'USDCAD',
    'USDCAD': 'USDCAD',
    'CHF': 'USDCHF',
    'USDCHF': 'USDCHF',
    'DXY': 'USDX',
    'USDX': 'USDX',
  };

  /// Stocks commonly offered as Exness stock CFDs.
  static const Set<String> stocks = {
    'AAPL', 'AMD', 'AMZN', 'BABA', 'BAC', 'DIS', 'GOOGL', 'IBM', 'INTC', 'JPM',
    'KO', 'MA', 'META', 'MSFT', 'NFLX', 'NVDA', 'ORCL', 'PFE', 'PG', 'TSLA',
    'V', 'WMT', 'XOM',
  };

  /// Exact Exness-style symbols shown on the desk. No crypto.
  static const List<String> allPairs = [
    // Metals
    'XAUUSD', 'XAGUSD', 'XPTUSD', 'XPDUSD', 'XCUUSD',
    // Energy
    'USOIL', 'UKOIL', 'XNGUSD',
    // Indices
    'US30', 'US500', 'USTEC', 'US2000', 'DE40', 'UK100', 'FR40', 'JP225', 'HK50',
    'AUS200', 'STOXX50', 'INDIA50', 'USDX', 'VIX',
    // FX majors
    'EURUSD', 'GBPUSD', 'USDJPY', 'AUDUSD', 'USDCAD', 'USDCHF', 'NZDUSD',
    // FX crosses
    'EURGBP', 'EURJPY', 'GBPJPY', 'AUDJPY', 'EURAUD', 'EURCHF', 'CADJPY', 'NZDJPY',
    'GBPCHF', 'AUDCAD', 'AUDNZD', 'EURCAD', 'EURNZD', 'GBPAUD', 'GBPCAD', 'GBPNZD',
    'CHFJPY', 'AUDCHF', 'CADCHF', 'NZDCAD', 'NZDCHF',
    // Stocks
    'AAPL', 'AMD', 'AMZN', 'BABA', 'BAC', 'DIS', 'GOOGL', 'IBM', 'INTC', 'JPM',
    'KO', 'MA', 'META', 'MSFT', 'NFLX', 'NVDA', 'ORCL', 'PFE', 'PG', 'TSLA',
    'V', 'WMT', 'XOM',
  ];

  static final Set<String> _allowed = {...allPairs};

  static String? of(String? coin) {
    if (coin == null || coin.isEmpty) return null;
    var name = coin.trim();
    if (name.startsWith('@')) name = name.substring(1);
    if (name.contains(':')) name = name.split(':').last;
    final key = name.toUpperCase();
    if (alias.containsKey(key)) {
      final mapped = alias[key]!;
      return _allowed.contains(mapped) ? mapped : null;
    }
    if (_allowed.contains(key)) return key;
    if (stocks.contains(key) && _allowed.contains(key)) return key;
    return null;
  }

  static bool isExness(String? coin) => of(coin) != null;

  static String label(String pair) {
    switch (pair) {
      case 'XAUUSD':
        return 'Gold';
      case 'XAGUSD':
        return 'Silver';
      case 'XPTUSD':
        return 'Platinum';
      case 'XPDUSD':
        return 'Palladium';
      case 'XCUUSD':
        return 'Copper';
      case 'US500':
        return 'S&P 500';
      case 'USTEC':
        return 'Nasdaq 100';
      case 'US30':
        return 'Dow Jones';
      case 'US2000':
        return 'Russell 2000';
      case 'USOIL':
        return 'WTI Oil';
      case 'UKOIL':
        return 'Brent Oil';
      case 'XNGUSD':
        return 'Natural Gas';
      case 'EURUSD':
        return 'Euro';
      case 'GBPUSD':
        return 'Pound';
      case 'USDJPY':
        return 'Yen';
      case 'USDX':
        return 'Dollar Index';
      case 'DE40':
        return 'Germany 40';
      case 'JP225':
        return 'Nikkei 225';
      case 'INDIA50':
        return 'India 50';
      default:
        return pair;
    }
  }

  static String groupOf(String pair) {
    const metals = {'XAUUSD', 'XAGUSD', 'XPTUSD', 'XPDUSD', 'XCUUSD'};
    const energy = {'USOIL', 'UKOIL', 'XNGUSD'};
    const indices = {
      'US30', 'US500', 'USTEC', 'US2000', 'DE40', 'UK100', 'FR40', 'JP225',
      'HK50', 'AUS200', 'STOXX50', 'INDIA50', 'USDX', 'VIX',
    };
    const forex = {
      'EURUSD', 'GBPUSD', 'USDJPY', 'AUDUSD', 'USDCAD', 'USDCHF', 'NZDUSD',
      'EURGBP', 'EURJPY', 'GBPJPY', 'AUDJPY', 'EURAUD', 'EURCHF', 'CADJPY',
      'NZDJPY', 'GBPCHF', 'AUDCAD', 'AUDNZD', 'EURCAD', 'EURNZD', 'GBPAUD',
      'GBPCAD', 'GBPNZD', 'CHFJPY', 'AUDCHF', 'CADCHF', 'NZDCAD', 'NZDCHF',
    };
    if (metals.contains(pair)) return 'Metals';
    if (energy.contains(pair)) return 'Energy';
    if (indices.contains(pair)) return 'Indices';
    if (forex.contains(pair)) return 'Forex';
    if (stocks.contains(pair)) return 'Stocks';
    return 'Other';
  }
}
