/// Deneme modu: sunucu henüz yayında değilken uygulamanın akışını denemek için
/// örnek cevaplar. Gerçek teşhis yapılmaz; her cevapta "ÖRNEK" yazar.
library;

Map<String, dynamic> demoResponse(String path, Map<String, dynamic> body) {
  switch (path) {
    case '/api/analyze-photo':
      return {
        'summary': '[ÖRNEK SONUÇ · Deneme modu] Fotoğraf gerçekten incelenmedi. Sunucu kurulunca gerçek teşhis gelecek.',
        'serviceCategory': 'elektrik',
        'findings': [
          {
            'name': 'Akü şarj lambası',
            'color': 'kırmızı',
            'severity': 'urgent',
            'meaning': 'Alternatör aküyü şarj etmiyor olabilir.',
            'advice': 'Güvenli bir yerde dur ve servisi ara.',
          },
          {
            'name': 'Motor arıza lambası',
            'color': 'sarı',
            'severity': 'watch',
            'meaning': 'Motorda kayıtlı bir arıza kodu var.',
            'advice': 'Kodu adaptörle okut.',
          },
        ],
      };
    case '/api/analyze-symptom':
      return {
        'summary': '[ÖRNEK SONUÇ · Deneme modu] Yazdıkların gerçekten incelenmedi. Sunucu kurulunca gerçek teşhis gelecek.',
        'serviceCategory': 'motor',
        'findings': [
          {
            'name': 'Ateşleme sistemi',
            'color': 'bilinmiyor',
            'severity': 'watch',
            'meaning': 'Titreme ve güç kaybı çoğunlukla buji veya bobinden kaynaklanır.',
            'advice': 'Birkaç gün içinde kontrol ettir.',
          },
        ],
      };
    case '/api/explain-code':
      final code = (body['code'] ?? '').toString();
      return {
        'title': '[ÖRNEK] $code açıklaması',
        'system': 'Motor',
        'explanation': 'Deneme modunda örnek açıklama gösteriliyor. Sunucu kurulunca gerçek açıklama gelecek.',
        'driveAdvice': 'Kısa sürede kontrol ettir.',
        'severity': 'watch',
        'possibleCauses': ['Sensör', 'Kablo bağlantısı'],
        'serviceCategory': 'motor',
      };
    case '/api/services':
      final lat = (body['lat'] as num?)?.toDouble() ?? 41.0;
      final lng = (body['lng'] as num?)?.toDouble() ?? 29.0;
      return {
        'places': [
          {
            'id': 'ornek_1',
            'name': '[ÖRNEK] Oto Elektrik Servisi',
            'address': 'Örnek Mah. 1. Sok.',
            'lat': lat + 0.008,
            'lng': lng + 0.004,
            'distanceKm': 0.9,
          },
          {
            'id': 'ornek_2',
            'name': '[ÖRNEK] Genel Bakım Servisi',
            'address': 'Örnek Cad. No: 5',
            'lat': lat - 0.02,
            'lng': lng + 0.01,
            'distanceKm': 2.4,
          },
        ],
      };
    case '/api/service-details':
      return {'phone': null, 'openNow': true, 'rating': null};
    case '/api/reports':
      return {'ok': true, 'id': 'ornek', 'path': '/rapor/ornek'};
    case '/api/cost-estimate':
      return {
        'min': 1500,
        'max': 4500,
        'items': ['[ÖRNEK] Parça', '[ÖRNEK] İşçilik'],
        'note': '[ÖRNEK] Deneme modu: gerçek tahmin sunucu kurulunca gelir.',
      };
    case '/api/fix-stats':
      return {
        'total': 0,
        'fixes': [],
        'options': ['Buji', 'Ateşleme bobini', 'Enjektör', 'Sensör değişimi', 'Kablo / soket onarımı', 'Akü', 'Sadece kod silindi', 'Diğer'],
      };
    default:
      // Kullanım kayıtları ve geri bildirim: deneme modunda bir yere gönderilmez.
      return {'ok': true};
  }
}
