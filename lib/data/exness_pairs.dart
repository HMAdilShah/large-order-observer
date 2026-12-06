/// Exness-listed CFD symbols (forex, metals, energy, indices, stocks).
/// No crypto (BTC/ETH/XRP/DOGE/SOL/…).
///
/// Desk shows every symbol below. Live big-order data appears where Hyperliquid
/// (or mapped aliases) has a matching market.
class ExnessPairs {
  ExnessPairs._();

  static const Map<String, String> alias = {
    // Metals
    'GOLD': 'XAUUSD',
    'XAU': 'XAUUSD',
    'XAUUSD': 'XAUUSD',
    'XAUUSD247': 'XAUUSD',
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
    'ALUMINIUM': 'XALUSD',
    'ALUMINUM': 'XALUSD',
    'XAL': 'XALUSD',
    'XALUSD': 'XALUSD',
    'NICKEL': 'XNIUSD',
    'XNI': 'XNIUSD',
    'XNIUSD': 'XNIUSD',
    'LEAD': 'XPBUSD',
    'XPB': 'XPBUSD',
    'XPBUSD': 'XPBUSD',
    'ZINC': 'XZNUSD',
    'XZN': 'XZNUSD',
    'XZNUSD': 'XZNUSD',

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
    'DE30': 'DE30',
    'DE40': 'DE30',
    'DAX': 'DE30',
    'GER40': 'DE30',
    'GER30': 'DE30',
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
    'ES35': 'ES35',
    'IBEX': 'ES35',
    'IT40': 'IT40',
    'CH20': 'CH20',
    'SG20': 'SG20',
    'China50': 'CHINA50',
    'CHINA50': 'CHINA50',
    'CN50': 'CHINA50',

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

    // FX majors / dollar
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
    'AAPL', 'ABBV', 'ABT', 'ADBE', 'ADP', 'AMD', 'AMGN', 'AMT', 'AMZN', 'AVGO',
    'BA', 'BABA', 'BAC', 'BEKE', 'BIDU', 'BILI', 'BIIB', 'BMY', 'C', 'CHTR',
    'CMCSA', 'CME', 'COIN', 'COST', 'CRM', 'CSCO', 'CSX', 'CVS', 'CVX', 'DIS',
    'EBAY', 'EDU', 'EQIX', 'F', 'FTNT', 'FUTU', 'GILD', 'GOOGL', 'HD', 'IBM',
    'INTC', 'INTU', 'ISRG', 'JD', 'JNJ', 'JPM', 'KO', 'LI', 'LIN', 'LLY', 'LMT',
    'MA', 'MCD', 'MDLZ', 'META', 'MMM', 'MO', 'MRK', 'MS', 'MSFT', 'NFLX', 'NIO',
    'NKE', 'NTES', 'NVDA', 'ORCL', 'PDD', 'PEP', 'PFE', 'PG', 'PLTR', 'PM',
    'PYPL', 'QCOM', 'REGN', 'SBUX', 'T', 'TAL', 'TME', 'TMO', 'TMUS', 'TSLA',
    'TSM', 'UNH', 'UPS', 'V', 'VIPS', 'VRTX', 'VZ', 'WFC', 'WMT', 'XOM', 'XPEV',
    'YUMC', 'ZTO',
  };

  /// Exact Exness-style symbols shown on the desk. No crypto.
  static const List<String> allPairs = [
    // Metals
    'XAUUSD', 'XAGUSD', 'XPTUSD', 'XPDUSD', 'XCUUSD', 'XALUSD', 'XNIUSD',
    'XPBUSD', 'XZNUSD',
    'XAUEUR', 'XAUGBP', 'XAUAUD', 'XAGEUR', 'XAGGBP', 'XAGAUD',
    // Energy
    'USOIL', 'UKOIL', 'XNGUSD',
    // Indices
    'US30', 'US500', 'USTEC', 'US2000', 'DE30', 'UK100', 'FR40', 'JP225', 'HK50',
    'AUS200', 'STOXX50', 'INDIA50', 'ES35', 'IT40', 'CH20', 'SG20', 'CHINA50',
    'USDX', 'VIX',
    // FX majors
    'EURUSD', 'GBPUSD', 'USDJPY', 'AUDUSD', 'USDCAD', 'USDCHF', 'NZDUSD',
    // FX crosses
    'EURGBP', 'EURJPY', 'GBPJPY', 'AUDJPY', 'EURAUD', 'EURCHF', 'CADJPY',
    'NZDJPY', 'GBPCHF', 'AUDCAD', 'AUDNZD', 'EURCAD', 'EURNZD', 'GBPAUD',
    'GBPCAD', 'GBPNZD', 'CHFJPY', 'AUDCHF', 'CADCHF', 'NZDCAD', 'NZDCHF',
    // FX exotics / minors commonly on Exness
    'USDCNH', 'USDHKD', 'USDTRY', 'USDZAR', 'USDMXN', 'USDSEK', 'USDNOK',
    'USDDKK', 'USDPLN', 'USDSGD', 'USDILS', 'EURTRY', 'EURZAR', 'EURMXN',
    'EURSEK', 'EURNOK', 'EURDKK', 'EURPLN', 'EURSGD', 'GBPTRY', 'GBPZAR',
    'GBPMXN', 'GBPSEK', 'GBPNOK', 'GBPDKK', 'GBPPLN', 'GBPSGD', 'GBPILS',
    'AUDSGD', 'AUDSEK', 'AUDNOK', 'AUDDKK', 'AUDPLN', 'AUDMXN',
    'AUDZAR', 'NZDSGD', 'NZDSEK', 'NZDNOK', 'NZDDKK', 'NZDPLN', 'NZDMXN',
    'NZDZAR', 'CADMXN', 'CADNOK', 'CADPLN', 'CHFDKK', 'CHFMXN', 'CHFNOK',
    'CHFPLN', 'CHFSEK', 'CHFSGD', 'CHFZAR', 'SGDJPY', 'SGDHKD', 'SEKJPY',
    'NOKJPY', 'MXNJPY', 'ZARJPY', 'DKKJPY', 'PLNJPY',
    // Stocks
    'AAPL', 'ABBV', 'ABT', 'ADBE', 'ADP', 'AMD', 'AMGN', 'AMT', 'AMZN', 'AVGO',
    'BA', 'BABA', 'BAC', 'BEKE', 'BIDU', 'BILI', 'BIIB', 'BMY', 'C', 'CHTR',
    'CMCSA', 'CME', 'COIN', 'COST', 'CRM', 'CSCO', 'CSX', 'CVS', 'CVX', 'DIS',
    'EBAY', 'EDU', 'EQIX', 'F', 'FTNT', 'FUTU', 'GILD', 'GOOGL', 'HD', 'IBM',
    'INTC', 'INTU', 'ISRG', 'JD', 'JNJ', 'JPM', 'KO', 'LI', 'LIN', 'LLY', 'LMT',
    'MA', 'MCD', 'MDLZ', 'META', 'MMM', 'MO', 'MRK', 'MS', 'MSFT', 'NFLX', 'NIO',
    'NKE', 'NTES', 'NVDA', 'ORCL', 'PDD', 'PEP', 'PFE', 'PG', 'PLTR', 'PM',
    'PYPL', 'QCOM', 'REGN', 'SBUX', 'T', 'TAL', 'TME', 'TMO', 'TMUS', 'TSLA',
    'TSM', 'UNH', 'UPS', 'V', 'VIPS', 'VRTX', 'VZ', 'WFC', 'WMT', 'XOM', 'XPEV',
    'YUMC', 'ZTO',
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
      case 'XAUEUR':
        return 'Gold/EUR';
      case 'XAUGBP':
        return 'Gold/GBP';
      case 'XAUAUD':
        return 'Gold/AUD';
      case 'XAGUSD':
        return 'Silver';
      case 'XAGEUR':
        return 'Silver/EUR';
      case 'XAGGBP':
        return 'Silver/GBP';
      case 'XAGAUD':
        return 'Silver/AUD';
      case 'XPTUSD':
        return 'Platinum';
      case 'XPDUSD':
        return 'Palladium';
      case 'XCUUSD':
        return 'Copper';
      case 'XALUSD':
        return 'Aluminum';
      case 'XNIUSD':
        return 'Nickel';
      case 'XPBUSD':
        return 'Lead';
      case 'XZNUSD':
        return 'Zinc';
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
      case 'DE30':
        return 'Germany 30';
      case 'JP225':
        return 'Nikkei 225';
      case 'INDIA50':
        return 'India 50';
      case 'ES35':
        return 'Spain 35';
      case 'IT40':
        return 'Italy 40';
      case 'CH20':
        return 'Switzerland 20';
      case 'SG20':
        return 'Singapore 20';
      case 'CHINA50':
        return 'China 50';
      default:
        return pair;
    }
  }

  static String groupOf(String pair) {
    const metals = {
      'XAUUSD', 'XAGUSD', 'XPTUSD', 'XPDUSD', 'XCUUSD', 'XALUSD', 'XNIUSD',
      'XPBUSD', 'XZNUSD', 'XAUEUR', 'XAUGBP', 'XAUAUD', 'XAGEUR', 'XAGGBP',
      'XAGAUD',
    };
    const energy = {'USOIL', 'UKOIL', 'XNGUSD'};
    const indices = {
      'US30', 'US500', 'USTEC', 'US2000', 'DE30', 'UK100', 'FR40', 'JP225',
      'HK50', 'AUS200', 'STOXX50', 'INDIA50', 'ES35', 'IT40', 'CH20', 'SG20',
      'CHINA50', 'USDX', 'VIX',
    };
    if (metals.contains(pair)) return 'Metals';
    if (energy.contains(pair)) return 'Energy';
    if (indices.contains(pair)) return 'Indices';
    if (stocks.contains(pair)) return 'Stocks';
    if (pair.length == 6 &&
        RegExp(r'^[A-Z]{6}$').hasMatch(pair) &&
        !stocks.contains(pair)) {
      return 'Forex';
    }
    return 'Other';
  }
}
