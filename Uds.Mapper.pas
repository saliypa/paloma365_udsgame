{ Преобразование JSON <-> DTO для UDS Partner API v2.

  Модуль намеренно не знает про HTTP: он берёт строку JSON и отдаёт запись,
  либо собирает тело запроса. Благодаря этому денежный путь (разбор maxPoints,
  cash, points и форма POST-тела) проверяется тестами без сети и без учётки. }
unit Uds.Mapper;

interface

uses
  System.SysUtils, System.JSON,
  Uds.Types;

type
  TUdsMapper = class
  public
    class function ParseSettings(const AJson: string): TUdsCompanySettings; static;
    class function ParseFind(const AJson: string): TUdsFindResult; static;
    class function ParseCalc(const AJson: string): TUdsPurchaseCalc; static;
    class function ParseOperation(const AJson: string): TUdsOperation; static;

    /// <summary>Разбирает тело GeneralError. Если это не JSON — код по HTTP-статусу.</summary>
    class function ParseError(const AJson: string; AStatusCode: Integer): EUdsError; static;

    /// <summary>Тело POST /operations/calc. Клиента опознаём по uid, а code
    ///  передаём для авторизации списания баллов — calc код не тратит.</summary>
    class function BuildCalcBody(const ACode, AUid: string;
      const ATotal, APoints: Currency): TJSONObject; static;

    /// <summary>Тело POST /operations. ACash обязан быть получен из calc.</summary>
    class function BuildOperationBody(const ACode, ACashierExternalId,
      AReceiptNumber, ANonce: string;
      const ATotal, ACash, APoints: Currency): TJSONObject; static;
  end;

implementation

{ Возвращает корневой объект или nil. Владение остаётся за вызывающим. }
function RootObject(const AJson: string): TJSONObject;
var
  V: TJSONValue;
begin
  Result := nil;
  V := TJSONObject.ParseJSONValue(AJson);
  if V is TJSONObject then
    Result := TJSONObject(V)
  else
    V.Free;
end;

procedure ReadCustomer(const AUser: TJSONObject; var ACustomer: TUdsCustomer);
var
  Participant, Tier: TJSONObject;
begin
  ACustomer.Clear;
  if AUser = nil then
    Exit;

  ACustomer.Uid := TJson.Str(AUser, 'uid');
  ACustomer.DisplayName := TJson.Str(AUser, 'displayName');
  ACustomer.Phone := TJson.Str(AUser, 'phone');

  Participant := TJson.Obj(AUser, 'participant');
  if Participant = nil then
    Exit;

  ACustomer.ParticipantId := TJson.Int(Participant, 'id');
  ACustomer.Points := TJson.Cur(Participant, 'points');
  ACustomer.DiscountRate := TJson.Dbl(Participant, 'discountRate');
  ACustomer.CashbackRate := TJson.Dbl(Participant, 'cashbackRate');

  Tier := TJson.Obj(Participant, 'membershipTier');
  if Tier <> nil then
    ACustomer.MembershipTier := TJson.Str(Tier, 'name');
end;

procedure ReadCalc(const APurchase: TJSONObject; var ACalc: TUdsPurchaseCalc);
begin
  ACalc.Clear;
  if APurchase = nil then
    Exit;

  ACalc.MaxPoints := TJson.Cur(APurchase, 'maxPoints');
  ACalc.Total := TJson.Cur(APurchase, 'total');
  ACalc.DiscountAmount := TJson.Cur(APurchase, 'discountAmount');
  ACalc.DiscountPercent := TJson.Dbl(APurchase, 'discountPercent');
  ACalc.Points := TJson.Cur(APurchase, 'points');
  ACalc.NetDiscount := TJson.Cur(APurchase, 'netDiscount');
  ACalc.Cash := TJson.Cur(APurchase, 'cash');
  ACalc.CashBack := TJson.Cur(APurchase, 'cashBack');
  ACalc.CertificatePoints := TJson.Cur(APurchase, 'certificatePoints');
  ACalc.MaxScoresDiscountPercent := TJson.Dbl(APurchase, 'maxScoresDiscount');
end;

{ TUdsMapper }

class function TUdsMapper.ParseSettings(const AJson: string): TUdsCompanySettings;
var
  Root: TJSONObject;
begin
  Result.Clear;
  Root := RootObject(AJson);
  if Root = nil then
    Exit;
  try
    Result.Id := TJson.Int(Root, 'id');
    Result.Name := TJson.Str(Root, 'name');
    Result.PromoCode := TJson.Str(Root, 'promoCode');
    Result.Currency := TJson.Str(Root, 'currency');
  finally
    Root.Free;
  end;
end;

class function TUdsMapper.ParseFind(const AJson: string): TUdsFindResult;
var
  Root: TJSONObject;
begin
  Result.Clear;
  Root := RootObject(AJson);
  if Root = nil then
    Exit;
  try
    ReadCustomer(TJson.Obj(Root, 'user'), Result.Customer);
    Result.Action := ParseAction(TJson.Str(Root, 'type'));
    Result.HasPurchase := TJson.Obj(Root, 'purchase') <> nil;
    if Result.HasPurchase then
      ReadCalc(TJson.Obj(Root, 'purchase'), Result.Purchase);
  finally
    Root.Free;
  end;
end;

class function TUdsMapper.ParseCalc(const AJson: string): TUdsPurchaseCalc;
var
  Root: TJSONObject;
begin
  Result.Clear;
  Root := RootObject(AJson);
  if Root = nil then
    Exit;
  try
    ReadCalc(TJson.Obj(Root, 'purchase'), Result);
  finally
    Root.Free;
  end;
end;

class function TUdsMapper.ParseOperation(const AJson: string): TUdsOperation;
var
  Root: TJSONObject;
begin
  Result.Clear;
  Root := RootObject(AJson);
  if Root = nil then
    Exit;
  try
    Result.Id := TJson.Int(Root, 'id');
    Result.Total := TJson.Cur(Root, 'total');
    Result.Cash := TJson.Cur(Root, 'cash');
    Result.Points := TJson.Cur(Root, 'points');
    Result.DateCreated := TJson.Str(Root, 'dateCreated');
  finally
    Root.Free;
  end;
end;

class function TUdsMapper.ParseError(const AJson: string; AStatusCode: Integer): EUdsError;
var
  Root: TJSONObject;
  Code, Msg: string;
begin
  Code := '';
  Msg := '';

  Root := RootObject(AJson);
  if Root <> nil then
    try
      Code := TJson.Str(Root, 'errorCode');
      Msg := TJson.Str(Root, 'message');
    finally
      Root.Free;
    end;

  if Code = '' then
    Code := 'http' + AStatusCode.ToString;

  Result := EUdsError.Create(Code, Msg, AStatusCode);
end;

class function TUdsMapper.BuildCalcBody(const ACode, AUid: string;
  const ATotal, APoints: Currency): TJSONObject;
var
  Participant, Receipt: TJSONObject;
begin
  if AUid = '' then
    raise EUdsTransportError.Create('Не задан идентификатор клиента');

  Result := TJSONObject.Create;
  try
    { Код на оплату авторизует списание баллов: без него сервер возвращает
      maxPoints=0 и cash без скидки. calc код НЕ расходует — тратит его только
      POST /operations, — поэтому передаём его на каждый пересчёт. }
    if ACode <> '' then
      Result.AddPair('code', ACode);

    Participant := TJSONObject.Create;
    Participant.AddPair('uid', AUid);
    Result.AddPair('participant', Participant);

    Receipt := TJSONObject.Create;
    Receipt.AddPair('total', TJson.Num(ATotal));
    Receipt.AddPair('points', TJson.Num(APoints));
    Result.AddPair('receipt', Receipt);
  except
    Result.Free;
    raise;
  end;
end;

class function TUdsMapper.BuildOperationBody(const ACode, ACashierExternalId,
  AReceiptNumber, ANonce: string; const ATotal, ACash, APoints: Currency): TJSONObject;
var
  Receipt, Cashier: TJSONObject;
begin
  if ACode = '' then
    raise EUdsTransportError.Create('Не задан код на оплату');

  Result := TJSONObject.Create;
  try
    Result.AddPair('code', ACode);

    Receipt := TJSONObject.Create;
    Receipt.AddPair('total', TJson.Num(ATotal));
    Receipt.AddPair('cash', TJson.Num(ACash));
    Receipt.AddPair('points', TJson.Num(APoints));
    if AReceiptNumber <> '' then
      Receipt.AddPair('number', AReceiptNumber);
    Result.AddPair('receipt', Receipt);

    if ACashierExternalId <> '' then
    begin
      Cashier := TJSONObject.Create;
      Cashier.AddPair('externalId', ACashierExternalId);
      Result.AddPair('cashier', Cashier);
    end;

    if ANonce <> '' then
      Result.AddPair('nonce', ANonce);
  except
    Result.Free;
    raise;
  end;
end;

end.
