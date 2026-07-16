{ Проверка денежного пути без сети и без учётки:
  разбор ответов (JSON — дословно из примеров спеки UDS) и форма тел запросов. }
program api_check;

{$APPTYPE CONSOLE}

uses
  System.SysUtils,
  System.JSON,
  Uds.Types,
  Uds.Mapper,
  Uds.Client;

const
  { Примеры из https://docs.uds.app (partner-v2.ru.yaml) }
  J_FIND =
    '{"user":{"uid":"23684cea-ca50-4c5c-b399-eb473e85b5ad","displayName":"John Doe",' +
    '"phone":"+12125551234","participant":{"id":789,"points":350.5,"discountRate":7,' +
    '"cashbackRate":7,"membershipTier":{"uid":"silver-tier","name":"Silver","rate":7}}},' +
    '"code":null,"type":"PURCHASE","purchase":{"maxPoints":200,"total":1000,' +
    '"skipLoyaltyTotal":0,"discountAmount":70,"discountPercent":7,"points":0,' +
    '"netDiscount":70,"certificatePoints":0,"cash":930,"cashBack":65.1,' +
    '"maxScoresDiscount":30}}';

  J_CALC =
    '{"user":{"uid":"23684cea-ca50-4c5c-b399-eb473e85b5ad","displayName":"John Doe"},' +
    '"purchase":{"maxPoints":200,"total":1000,"discountAmount":70,"discountPercent":7,' +
    '"points":200,"netDiscount":270,"certificatePoints":0,"cash":730,"cashBack":51.1,' +
    '"maxScoresDiscount":30}}';

  J_OPER =
    '{"id":2070498,"dateCreated":"2018-09-21T07:48:22.771Z","action":"PURCHASE",' +
    '"state":"NORMAL","customer":{"uid":"23684cea-ca50-4c5c-b399-eb473e85b5ad",' +
    '"displayName":"John Doe"},"points":200,"certificatePoints":0,"cash":730,"total":1000}';

  J_ERR = '{"errorCode":"insufficientFunds","message":"Not enough points"}';

  { Клиент найден, но кода на оплату у него нет (сертификат). }
  J_CERT = '{"user":{"uid":"u-1","displayName":"X"},"type":"CERTIFICATE","purchase":null}';

var
  Failures: Integer = 0;

procedure Check(const AName: string; ACondition: Boolean; const AGot: string = '');
begin
  if ACondition then
    Writeln('  ok   ', AName)
  else
  begin
    Inc(Failures);
    Writeln('  FAIL ', AName, '   (получено: ', AGot, ')');
  end;
end;

procedure TestFind;
var
  R: TUdsFindResult;
begin
  Writeln('GET /customers/find');
  R := TUdsMapper.ParseFind(J_FIND);
  Check('клиент разобран', R.Customer.DisplayName = 'John Doe', R.Customer.DisplayName);
  Check('uid разобран', R.Customer.Uid = '23684cea-ca50-4c5c-b399-eb473e85b5ad');
  Check('баланс баллов = 350.5', R.Customer.Points = 350.5, CurToStrInv(R.Customer.Points));
  Check('уровень (membershipTier)', R.Customer.MembershipTier = 'Silver', R.Customer.MembershipTier);
  Check('type = PURCHASE', R.Action = paPurchase);
  Check('расчёт присутствует', R.HasPurchase);
  Check('maxPoints = 200', R.Purchase.MaxPoints = 200, CurToStrInv(R.Purchase.MaxPoints));
  Check('cash = 930 (списания нет)', R.Purchase.Cash = 930, CurToStrInv(R.Purchase.Cash));
  Check('скидка 7% = 70', R.Purchase.DiscountAmount = 70);
  Check('кешбэк = 65.1', R.Purchase.CashBack = 65.1, CurToStrInv(R.Purchase.CashBack));
end;

procedure TestNonPurchaseCode;
var
  R: TUdsFindResult;
begin
  Writeln('код не для покупки (CERTIFICATE)');
  R := TUdsMapper.ParseFind(J_CERT);
  Check('type <> PURCHASE распознан', R.Action = paCertificate);
  Check('purchase = null -> HasPurchase = False', not R.HasPurchase);
  Check('нулевые суммы, а не мусор', R.Purchase.Cash = 0);
end;

procedure TestCalcAndOperation;
var
  C: TUdsPurchaseCalc;
  O: TUdsOperation;
begin
  Writeln('POST /operations/calc');
  C := TUdsMapper.ParseCalc(J_CALC);
  Check('cash = 730 (списано 200 баллов)', C.Cash = 730, CurToStrInv(C.Cash));
  Check('points = 200', C.Points = 200);
  Check('итоговая скидка = 270', C.NetDiscount = 270);

  Writeln('POST /operations');
  O := TUdsMapper.ParseOperation(J_OPER);
  Check('id операции', O.Id = 2070498, O.Id.ToString);
  Check('cash из ответа = 730', O.Cash = 730, CurToStrInv(O.Cash));
  Check('points = 200', O.Points = 200);
end;

procedure TestBodies;
var
  Body: TJSONObject;
  S: string;
begin
  Writeln('тела запросов');

  Body := TUdsMapper.BuildCalcBody('456123', 'u-42', 1234.56, 100);
  try
    S := Body.ToJSON;
    Check('calc: клиент по uid',
      S.Contains('"participant"') and S.Contains('"uid":"u-42"'), S);
    Check('calc: code передан — авторизует списание баллов',
      S.Contains('"code":"456123"'), S);
    Check('calc: деньги с точкой, не запятой', S.Contains('"total":1234.56'), S);
    Check('calc: points передан', S.Contains('"points":100.00'), S);
  finally
    Body.Free;
  end;

  Body := TUdsMapper.BuildOperationBody('456123', 'cashier-7', '№17', 'nonce-1',
    1000, 730, 200);
  try
    S := Body.ToJSON;
    Check('operation: проводим по коду', S.Contains('"code":"456123"'), S);
    Check('operation: cashier.externalId — объект',
      S.Contains('"cashier"') and S.Contains('"externalId":"cashier-7"'), S);
    Check('operation: receipt.cash из calc', S.Contains('"cash":730.00'), S);
    Check('operation: nonce (идемпотентность)', S.Contains('"nonce":"nonce-1"'), S);
    Check('operation: номер чека', S.Contains('"number"'), S);
  finally
    Body.Free;
  end;

  { Без кода операцию проводить нельзя — это защита от «списания без клиента». }
  try
    Body := TUdsMapper.BuildOperationBody('', 'c', '', '', 100, 100, 0);
    Body.Free;
    Check('пустой код -> исключение', False);
  except
    on E: EUdsTransportError do
      Check('пустой код -> исключение', True);
  end;
end;

procedure TestErrors;
var
  E: EUdsError;
begin
  Writeln('ошибки');

  E := TUdsMapper.ParseError(J_ERR, 400);
  try
    Check('errorCode разобран', E.ErrorCode = 'insufficientFunds', E.ErrorCode);
    Check('текст для кассира по-русски',
      E.UserMessage = 'Недостаточно баллов на счёте клиента', E.UserMessage);
  finally
    E.Free;
  end;

  E := TUdsMapper.ParseError('<html>502 Bad Gateway</html>', 502);
  try
    Check('не-JSON ответ не роняет плагин', E.ErrorCode = 'http502', E.ErrorCode);
  finally
    E.Free;
  end;
end;

procedure TestAuthAndMoney;
begin
  Writeln('авторизация и деньги');
  { base64("123456:secret") = MTIzNDU2OnNlY3JldA== }
  Check('Basic-заголовок', BasicAuthHeader('123456', 'secret') = 'Basic MTIzNDU2OnNlY3JldA==',
    BasicAuthHeader('123456', 'secret'));
  Check('длинный ключ без переноса строки',
    not BasicAuthHeader('123456', StringOfChar('k', 200)).Contains(#13) and
    not BasicAuthHeader('123456', StringOfChar('k', 200)).Contains(#10));

  Check('деньги инвариантно: 1234.5 -> "1234.50"', CurToStrInv(1234.5) = '1234.50');
  Check('баллы округляются вниз: 199.99 -> 199', FloorPoints(199.99) = 199);
  Check('баллы округляются вниз: 200.0 -> 200', FloorPoints(200) = 200);
end;

begin
  TestFind;
  TestNonPurchaseCode;
  TestCalcAndOperation;
  TestBodies;
  TestErrors;
  TestAuthAndMoney;

  Writeln;
  if Failures = 0 then
    Writeln('ИТОГ: все проверки пройдены')
  else
    Writeln('ИТОГ: провалено проверок: ', Failures);
  ExitCode := Failures;
end.
