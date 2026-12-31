/// Sigla breve di una piattaforma RAWG, usata dove lo spazio è poco. Per la
/// lettura vocale passare sempre il nome completo.
String shortPlatformName(String platform) => switch (platform) {
      'PlayStation 5' => 'PS5',
      'PlayStation 4' => 'PS4',
      'PlayStation 3' => 'PS3',
      'Xbox Series S/X' || 'Xbox Series X/S' => 'Xbox X|S',
      'Nintendo Switch' => 'Switch',
      'Nintendo Switch 2' => 'Switch 2',
      _ => platform,
    };
