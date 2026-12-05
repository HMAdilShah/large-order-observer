/// Exness tradeable symbols and Hyperliquid / Coinglass aliases.
class ExnessPairs {
  ExnessPairs._();

  static const Map<String, String> alias = {
    // Metals
    'GOLD': 'XAUUSD', 'XAU': 'XAUUSD', 'XAUUSD': 'XAUUSD', 'GLDMINE': 'XAUUSD',
    'GOLDJM': 'XAUUSD',
    'SILVER': 'XAGUSD', 'XAG': 'XAGUSD', 'XAGUSD': 'XAGUSD', 'SILVERJM': 'XAGUSD',
    'PLATINUM': 'XPTUSD', 'XPT': 'XPTUSD', 'XPTUSD': 'XPTUSD',
    'PALLADIUM': 'XPDUSD', 'XPD': 'XPDUSD', 'XPDUSD': 'XPDUSD',
    'COPPER': 'XCUUSD', 'XCU': 'XCUUSD', 'XCUUSD': 'XCUUSD',
    'ALUMINIUM': 'XALUSD', 'ALUMINUM': 'XALUSD',

    // Indices
    'SP500': 'US500', 'US500': 'US500', 'USA500': 'US500', 'SPX': 'US500',
    'NASDAQ': 'USTEC', 'NAS100': 'USTEC', 'NDX': 'USTEC', 'US100': 'USTEC',
    'USTEC': 'USTEC', 'USTECH': 'USTEC', 'USA100': 'USTEC', 'XYZ100': 'USTEC',
    'DJI': 'US30', 'DJ30': 'US30', 'US30': 'US30', 'DOW': 'US30', 'YM': 'US30',
    'JP225': 'JP225', 'JPN225': 'JP225', 'NI225': 'JP225', 'NIKKEI': 'JP225',
    'HK50': 'HK50', 'HKG50': 'HK50',
    'UK100': 'UK100', 'FTSE': 'UK100',
    'DE30': 'DE40', 'DE40': 'DE40', 'DAX': 'DE40', 'GER40': 'DE40',
    'FR40': 'FR40', 'CAC': 'FR40',
    'AUS200': 'AUS200', 'AU200': 'AUS200',
    'STOXX50': 'STOXX50', 'EU50': 'STOXX50',
    'SMALL2000': 'US2000', 'RUT': 'US2000', 'US2000': 'US2000',
    'NIFTY': 'INDIA50', 'INDIA50': 'INDIA50', 'KR200': 'KOSP200', 'IBOV': 'BRCOMP',
    'VIX': 'VIX',

    // Energy / softs
    'CL': 'USOIL', 'WTI': 'USOIL', 'USOIL': 'USOIL', 'OIL': 'USOIL', 'CRUDE': 'USOIL',
    'BRENTOIL': 'UKOIL', 'BRENT': 'UKOIL', 'UKOIL': 'UKOIL',
    'NATGAS': 'XNGUSD', 'NG': 'XNGUSD', 'XNGUSD': 'XNGUSD',
    'USENERGY': 'XLE', 'XLE': 'XLE',
    'TTF': 'NATGAS',

    // FX majors / minors
    'EUR': 'EURUSD', 'EURUSD': 'EURUSD',
    'GBP': 'GBPUSD', 'GBPUSD': 'GBPUSD',
    'JPY': 'USDJPY', 'USDJPY': 'USDJPY',
    'AUD': 'AUDUSD', 'AUDUSD': 'AUDUSD',
    'NZD': 'NZDUSD', 'NZDUSD': 'NZDUSD',
    'CAD': 'USDCAD', 'USDCAD': 'USDCAD',
    'CHF': 'USDCHF', 'USDCHF': 'USDCHF',
    'DXY': 'USDX', 'USDX': 'USDX', 'USBOND': 'USTBond',
    'KRW': 'USDKRW', 'NOK': 'USDNOK',

    // Crypto majors on Exness
    'BTC': 'BTCUSD', 'BITCOIN': 'BTCUSD', 'BTCUSD': 'BTCUSD',
    'ETH': 'ETHUSD', 'ETHEREUM': 'ETHUSD', 'ETHUSD': 'ETHUSD',
    'SOL': 'SOLUSD', 'SOLUSD': 'SOLUSD',
    'XRP': 'XRPUSD', 'XRPUSD': 'XRPUSD',
    'DOGE': 'DOGEUSD', 'DOGEUSD': 'DOGEUSD',
    'ADA': 'ADAUSD', 'ADAUSD': 'ADAUSD',
    'LTC': 'LTCUSD', 'LTCUSD': 'LTCUSD',
    'BCH': 'BCHUSD', 'BCHUSD': 'BCHUSD',
    'LINK': 'LINKUSD', 'LINKUSD': 'LINKUSD',
    'DOT': 'DOTUSD', 'DOTUSD': 'DOTUSD',
    'AVAX': 'AVAXUSD', 'AVAXUSD': 'AVAXUSD',
    'MATIC': 'MATICUSD', 'POL': 'MATICUSD', 'MATICUSD': 'MATICUSD',
    'BNB': 'BNBUSD', 'BNBUSD': 'BNBUSD',
    'ATOM': 'ATOMUSD', 'ATOMUSD': 'ATOMUSD',
    'NEAR': 'NEARUSD', 'NEARUSD': 'NEARUSD',
    'APT': 'APTUSD', 'APTUSD': 'APTUSD',
    'ARB': 'ARBUSD', 'ARBUSD': 'ARBUSD',
    'OP': 'OPUSD', 'OPUSD': 'OPUSD',
    'SUI': 'SUIUSD', 'SUIUSD': 'SUIUSD',
    'TON': 'TONUSD', 'TONUSD': 'TONUSD',
    'TRX': 'TRXUSD', 'TRXUSD': 'TRXUSD',
    'UNI': 'UNIUSD', 'UNIUSD': 'UNIUSD',
    'AAVE': 'AAVEUSD', 'AAVEUSD': 'AAVEUSD',
    'XLM': 'XLMUSD', 'XLMUSD': 'XLMUSD',
    'ETC': 'ETCUSD', 'ETCUSD': 'ETCUSD',
    'FIL': 'FILUSD', 'FILUSD': 'FILUSD',
    'ICP': 'ICPUSD', 'ICPUSD': 'ICPUSD',
    'INJ': 'INJUSD', 'INJUSD': 'INJUSD',
    'SEI': 'SEIUSD', 'SEIUSD': 'SEIUSD',
    'TIA': 'TIAUSD', 'TIAUSD': 'TIAUSD',
    'RENDER': 'RENDERUSD', 'RNDR': 'RENDERUSD',
    'PAXG': 'PAXGUSD', 'PAXGUSD': 'PAXGUSD',
  };

  static const Set<String> stocks = {
    'AAPL', 'ABBV', 'ABT', 'ACN', 'ADBE', 'ADP', 'AMD', 'AMGN', 'AMT', 'AMZN', 'ANT',
    'APP', 'ARM', 'ASML', 'AVGO', 'BA', 'BABA', 'BAC', 'BB', 'BEKE', 'BIDU', 'BIIB',
    'BILI', 'BMY', 'BX', 'C', 'CAT', 'CHTR', 'CMCSA', 'CME', 'COIN', 'COST', 'CRCL',
    'CRWD', 'CSCO', 'CSX', 'CVS', 'CVX', 'DELL', 'DKNG', 'EBAY', 'EDU', 'EQIX', 'F',
    'FTNT', 'FUTU', 'GILD', 'GME', 'GOOGL', 'HD', 'HIMS', 'HOOD', 'IBM', 'INTC',
    'INTU', 'ISRG', 'JD', 'JNJ', 'JPM', 'KO', 'LI', 'LIN', 'LLY', 'LMT', 'MA', 'MCD',
    'MDLZ', 'META', 'MMM', 'MO', 'MRK', 'MS', 'MSFT', 'MSTR', 'MU', 'NFLX', 'NIO',
    'NKE', 'NTES', 'NVDA', 'ORCL', 'PANW', 'PDD', 'PEP', 'PFE', 'PG', 'PLTR', 'PM',
    'PYPL', 'QCOM', 'RBLX', 'RDDT', 'REGN', 'RIVN', 'SBUX', 'SMCI', 'SNAP', 'SNOW',
    'SPCX', 'T', 'TAL', 'TME', 'TMO', 'TMUS', 'TSLA', 'TSM', 'TTWO', 'UNH', 'UPS',
    'V', 'VIPS', 'VRTX', 'VZ', 'WFC', 'WMT', 'XOM', 'XPEV', 'YUMC', 'ZM', 'ZTO',
  };

  /// Broad Exness CFD universe shown on the desk.
  static const List<String> allPairs = [
    // Metals
    'XAUUSD', 'XAGUSD', 'XPTUSD', 'XPDUSD', 'XCUUSD',
    // Energy
    'USOIL', 'UKOIL', 'XNGUSD',
    // Indices
    'US30', 'US500', 'USTEC', 'US2000', 'DE40', 'UK100', 'FR40', 'JP225', 'HK50',
    'AUS200', 'STOXX50', 'USDX', 'VIX',
    // FX majors
    'EURUSD', 'GBPUSD', 'USDJPY', 'AUDUSD', 'USDCAD', 'USDCHF', 'NZDUSD',
    // FX crosses
    'EURGBP', 'EURJPY', 'GBPJPY', 'AUDJPY', 'EURAUD', 'EURCHF', 'CADJPY', 'NZDJPY',
    'GBPCHF', 'AUDCAD', 'AUDNZD', 'EURCAD', 'EURNZD', 'GBPAUD', 'GBPCAD', 'GBPNZD',
    'CHFJPY', 'AUDCHF', 'CADCHF', 'NZDCAD', 'NZDCHF',
    // Crypto
    'BTCUSD', 'ETHUSD', 'SOLUSD', 'XRPUSD', 'DOGEUSD', 'ADAUSD', 'LTCUSD', 'BCHUSD',
    'LINKUSD', 'DOTUSD', 'AVAXUSD', 'MATICUSD', 'BNBUSD', 'ATOMUSD', 'NEARUSD',
    'APTUSD', 'ARBUSD', 'OPUSD', 'SUIUSD', 'TONUSD', 'TRXUSD', 'UNIUSD', 'AAVEUSD',
    'XLMUSD', 'ETCUSD', 'FILUSD', 'ICPUSD', 'INJUSD', 'SEIUSD', 'TIAUSD', 'PAXGUSD',
    // Popular stocks on Exness
    'AAPL', 'MSFT', 'NVDA', 'TSLA', 'AMZN', 'META', 'GOOGL', 'NFLX', 'AMD', 'BABA',
    'INTC', 'ORCL', 'COIN', 'PLTR', 'BAC', 'JPM', 'V', 'MA', 'XOM', 'DIS',
  ];

  static String? of(String? coin) {
    if (coin == null || coin.isEmpty) return null;
    var name = coin.trim();
    if (name.startsWith('@')) name = name.substring(1);
    if (name.contains(':')) name = name.split(':').last;
    // Strip leading k for kPEPE-style tickers.
    if (name.length > 1 && name.startsWith('k') && name[1].toUpperCase() == name[1]) {
      name = name.substring(1);
    }
    final key = name.toUpperCase();
    if (alias.containsKey(key)) return alias[key];
    if (stocks.contains(key)) return key;
    if (allPairs.contains(key)) return key;
    if (key.endsWith('USD') && key.length >= 6) return key;
    // Hyperliquid crypto tickers -> Exness XXXUSD when that pair exists.
    final asUsd = '${key}USD';
    if (allPairs.contains(asUsd) || alias.containsKey(asUsd)) return asUsd;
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
      case 'BTCUSD':
        return 'Bitcoin';
      case 'ETHUSD':
        return 'Ethereum';
      case 'SOLUSD':
        return 'Solana';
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
      default:
        return pair;
    }
  }

  static String groupOf(String pair) {
    if (pair.startsWith('XAU') ||
        pair.startsWith('XAG') ||
        pair.startsWith('XPT') ||
        pair.startsWith('XPD') ||
        pair.startsWith('XCU')) {
      return 'Metals';
    }
    if (pair == 'USOIL' || pair == 'UKOIL' || pair == 'XNGUSD') return 'Energy';
    if (pair.endsWith('USD') &&
        pair.length <= 7 &&
        !pair.startsWith('BTC') &&
        !pair.startsWith('ETH') &&
        !pair.startsWith('SOL') &&
        !pair.startsWith('XRP') &&
        !pair.startsWith('DOG') &&
        !pair.startsWith('ADA') &&
        !pair.startsWith('LTC') &&
        !pair.startsWith('BNB') &&
        !stocks.contains(pair)) {
      // FX often 6 chars like EURUSD; crypto also *USD — treat short FX set.
      const fx = {
        'EURUSD', 'GBPUSD', 'USDJPY', 'AUDUSD', 'USDCAD', 'USDCHF', 'NZDUSD',
        'EURGBP', 'EURJPY', 'GBPJPY', 'AUDJPY', 'EURAUD', 'EURCHF', 'CADJPY',
        'NZDJPY', 'GBPCHF', 'AUDCAD', 'AUDNZD', 'EURCAD', 'EURNZD', 'GBPAUD',
        'GBPCAD', 'GBPNZD', 'CHFJPY', 'AUDCHF', 'CADCHF', 'NZDCAD', 'NZDCHF',
        'USDX',
      };
      if (fx.contains(pair)) return 'Forex';
    }
    if (const {
      'US30', 'US500', 'USTEC', 'US2000', 'DE40', 'UK100', 'FR40', 'JP225',
      'HK50', 'AUS200', 'STOXX50', 'VIX',
    }.contains(pair)) {
      return 'Indices';
    }
    if (pair.endsWith('USD') && pair.length > 6) return 'Crypto';
    if (stocks.contains(pair)) return 'Stocks';
    if (pair.endsWith('USD')) return 'Crypto';
    return 'Other';
  }
}
