import 'package:arac_teshis/obd/dtc_database.dart';
import 'package:arac_teshis/obd/dtc_parser.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('decodeDtc', () {
    test('P kodları', () {
      expect(decodeDtc('0133'), 'P0133');
      expect(decodeDtc('2002'), 'P2002');
      expect(decodeDtc('242F'), 'P242F');
    });
    test('C, B, U kodları', () {
      expect(decodeDtc('4123'), 'C0123');
      expect(decodeDtc('9001'), 'B1001');
      expect(decodeDtc('C100'), 'U0100');
    });
  });

  group('parseDtcResponse', () {
    test('eski protokol (CAN olmayan), boşluklu', () {
      expect(parseDtcResponse('43 01 33 00 00 00 00\r\r>'), ['P0133']);
    });
    test('CAN, sayaç baytlı, boşluksuz', () {
      expect(parseDtcResponse('430201330134'), ['P0133', 'P0134']);
    });
    test('arıza yok', () {
      expect(parseDtcResponse('4300'), isEmpty);
      expect(parseDtcResponse('NO DATA'), isEmpty);
    });
    test('çok çerçeveli CAN cevabı', () {
      const raw = '00A\r0:430420020401\r1:0300030400\r';
      expect(parseDtcResponse(raw), ['P2002', 'P0401', 'P0300', 'P0304']);
    });
    test('SEARCHING önekli cevap', () {
      expect(parseDtcResponse('SEARCHING...\r43030000000000'), ['P0300']);
    });
    test('bekleyen kodlar (mod 07)', () {
      expect(parseDtcResponse('47010420', responseMode: '47'), ['P0420']);
    });
  });

  group('canlı veri', () {
    test('devir', () => expect(parseRpm('410C1AF8'), 1726));
    test('hız', () => expect(parseSpeed('410D40'), 64));
    test('motor sıcaklığı', () => expect(parseCoolant('41 05 81'), 89));
    test('voltaj', () => expect(parseVoltage('12.6V'), 12.6));
    test('araç yok', () => expect(isNoVehicleResponse('UNABLE TO CONNECT'), isTrue));
  });

  test('bilinmeyen kod için genel açıklama', () {
    final info = lookupDtc('P0399');
    expect(info.system, 'Ateşleme / tekleme');
    expect(isKnownDtc('P2002'), isTrue);
  });
}
