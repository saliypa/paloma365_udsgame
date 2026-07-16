{ Типы данных и коды ошибок UDS Partner API v2 (https://docs.uds.app/).
  Модуль не зависит ни от VCL, ни от транспорта: его можно покрывать тестами
  отдельно от сети и от интерфейса. }
unit Uds.Types;

interface

uses
  System.SysUtils, System.JSON;

type
  /// <summary>Ошибка, которую вернул сервер UDS (HTTP 4xx и тело GeneralError).</summary>
  EUdsError = class(Exception)
  private
    FErrorCode: string;
    FStatusCode: Integer;
  public
    constructor Create(const AErrorCode, AMessage: string; AStatusCode: Integer);
    /// <summary>errorCode из ответа: notFound / badRequest / forbidden / ...</summary>
    property ErrorCode: string read FErrorCode;
    property StatusCode: Integer read FStatusCode;
    /// <summary>Текст для кассира: понятно, что делать дальше.</summary>
    function UserMessage: string;
  end;

  /// <summary>Нет сети, отказ TLS, таймаут — словом, до сервера не дошли.</summary>
  EUdsTransportError = class(Exception);

  /// <summary>Тип действия, связанного с кодом на оплату (PurchaseTokenAction).</summary>
  TUdsPurchaseAction = (paPurchase, paBonusItemsPurchase, paGoodsOrderComplete,
    paCertificate, paUnknown);

  TUdsCustomer = record
    Uid: string;
    DisplayName: string;
    Phone: string;
    ParticipantId: Int64;
    /// <summary>Текущий баланс баллов.</summary>
    Points: Currency;
    DiscountRate: Double;
    CashbackRate: Double;
    MembershipTier: string;
    procedure Clear;
  end;

  /// <summary>PurchaseCalc: это считает сервер, а не плагин.
  ///  Cash берём отсюда и отправляем в POST /operations без изменений.</summary>
  TUdsPurchaseCalc = record
    /// <summary>Потолок списания с учётом баланса и настроек лояльности.</summary>
    MaxPoints: Currency;
    Total: Currency;
    DiscountAmount: Currency;
    DiscountPercent: Double;
    /// <summary>Сколько баллов списывается в этом расчёте.</summary>
    Points: Currency;
    NetDiscount: Currency;
    /// <summary>Сумма к оплате после скидки и списания баллов.</summary>
    Cash: Currency;
    /// <summary>Баллы, которые клиент получит за эту покупку.</summary>
    CashBack: Currency;
    CertificatePoints: Currency;
    /// <summary>Предел списания баллами в % от чека.</summary>
    MaxScoresDiscountPercent: Double;
    procedure Clear;
  end;

  TUdsFindResult = record
    Customer: TUdsCustomer;
    Action: TUdsPurchaseAction;
    HasPurchase: Boolean;
    Purchase: TUdsPurchaseCalc;
    procedure Clear;
  end;

  TUdsOperation = record
    Id: Int64;
    Total: Currency;
    Cash: Currency;
    Points: Currency;
    DateCreated: string;
    procedure Clear;
  end;

  TUdsCompanySettings = record
    Id: Int64;
    Name: string;
    PromoCode: string;
    Currency: string;
    procedure Clear;
  end;

  /// <summary>Безопасное чтение из TJSONObject: null, отсутствующее поле и
  ///  чужой тип не должны ронять кассу.</summary>
  TJson = record
    class function Obj(const AParent: TJSONObject; const AName: string): TJSONObject; static;
    class function Str(const AParent: TJSONObject; const AName: string;
      const ADefault: string = ''): string; static;
    class function Cur(const AParent: TJSONObject; const AName: string;
      const ADefault: Currency = 0): Currency; static;
    class function Dbl(const AParent: TJSONObject; const AName: string;
      const ADefault: Double = 0): Double; static;
    class function Int(const AParent: TJSONObject; const AName: string;
      const ADefault: Int64 = 0): Int64; static;
    /// <summary>Деньги в JSON-число без потери точности и без учёта локали.</summary>
    class function Num(const AValue: Currency): TJSONNumber; static;
  end;

/// <summary>Формат денежной суммы: всегда точка, независимо от локали кассы.</summary>
function CurToStrInv(const AValue: Currency; ADecimals: Integer = 2): string;
function ParseAction(const AValue: string): TUdsPurchaseAction;
/// <summary>Баллы округляются только вниз — требование UDS.</summary>
function FloorPoints(const AValue: Currency): Currency;

implementation

var
  InvSettings: TFormatSettings;

function CurToStrInv(const AValue: Currency; ADecimals: Integer): string;
begin
  Result := FloatToStrF(AValue, ffFixed, 19, ADecimals, InvSettings);
end;

function ParseAction(const AValue: string): TUdsPurchaseAction;
begin
  if SameText(AValue, 'PURCHASE') then Result := paPurchase
  else if SameText(AValue, 'BONUS_ITEMS_PURCHASE') then Result := paBonusItemsPurchase
  else if SameText(AValue, 'GOODS_ORDER_COMPLETE') then Result := paGoodsOrderComplete
  else if SameText(AValue, 'CERTIFICATE') then Result := paCertificate
  else Result := paUnknown;
end;

function FloorPoints(const AValue: Currency): Currency;
begin
  if AValue <= 0 then
    Result := 0
  else
    Result := Int(AValue);
end;

{ EUdsError }

constructor EUdsError.Create(const AErrorCode, AMessage: string; AStatusCode: Integer);
begin
  inherited Create(AMessage);
  FErrorCode := AErrorCode;
  FStatusCode := AStatusCode;
end;

function EUdsError.UserMessage: string;
begin
  { Сервер присылает message, но он рассчитан на разработчика. Кассиру нужен
    текст, из которого понятно, что делать. }
  if SameText(FErrorCode, 'notFound') then
    Result := 'Клиент с таким кодом не найден'
  else if SameText(FErrorCode, 'forbidden') then
    Result := 'Доступ запрещён. Проверьте ID компании и API-ключ'
  else if SameText(FErrorCode, 'unauthorized') then
    Result := 'Не пройдена авторизация. Проверьте ID компании и API-ключ'
  else if SameText(FErrorCode, 'insufficientFunds') then
    Result := 'Недостаточно баллов на счёте клиента'
  else if SameText(FErrorCode, 'discountLimitExceed') then
    Result := 'Превышен лимит скидки по настройкам лояльности'
  else if Message <> '' then
    Result := Message
  else
    Result := 'Ошибка UDS (' + FErrorCode + ')';
end;

{ Записи }

procedure TUdsCustomer.Clear;
begin
  Self := Default(TUdsCustomer);
end;

procedure TUdsPurchaseCalc.Clear;
begin
  Self := Default(TUdsPurchaseCalc);
end;

procedure TUdsFindResult.Clear;
begin
  Self := Default(TUdsFindResult);
end;

procedure TUdsOperation.Clear;
begin
  Self := Default(TUdsOperation);
end;

procedure TUdsCompanySettings.Clear;
begin
  Self := Default(TUdsCompanySettings);
end;

{ TJson }

class function TJson.Obj(const AParent: TJSONObject; const AName: string): TJSONObject;
var
  V: TJSONValue;
begin
  Result := nil;
  if AParent = nil then
    Exit;
  V := AParent.GetValue(AName);
  if V is TJSONObject then
    Result := TJSONObject(V);
end;

class function TJson.Str(const AParent: TJSONObject; const AName, ADefault: string): string;
var
  V: TJSONValue;
begin
  Result := ADefault;
  if AParent = nil then
    Exit;
  V := AParent.GetValue(AName);
  if (V = nil) or (V is TJSONNull) then
    Exit;
  Result := V.Value;
end;

class function TJson.Cur(const AParent: TJSONObject; const AName: string;
  const ADefault: Currency): Currency;
var
  V: TJSONValue;
begin
  Result := ADefault;
  if AParent = nil then
    Exit;
  V := AParent.GetValue(AName);
  if not (V is TJSONNumber) then
    Exit;
  Result := TJSONNumber(V).AsDouble;
end;

class function TJson.Dbl(const AParent: TJSONObject; const AName: string;
  const ADefault: Double): Double;
var
  V: TJSONValue;
begin
  Result := ADefault;
  if AParent = nil then
    Exit;
  V := AParent.GetValue(AName);
  if not (V is TJSONNumber) then
    Exit;
  Result := TJSONNumber(V).AsDouble;
end;

class function TJson.Int(const AParent: TJSONObject; const AName: string;
  const ADefault: Int64): Int64;
var
  V: TJSONValue;
begin
  Result := ADefault;
  if AParent = nil then
    Exit;
  V := AParent.GetValue(AName);
  if not (V is TJSONNumber) then
    Exit;
  Result := TJSONNumber(V).AsInt64;
end;

class function TJson.Num(const AValue: Currency): TJSONNumber;
begin
  { Строкой намеренно: TJSONNumber поверх Double даёт хвосты вроде
    0.1000000000000000055 и портит суммы в чеке. }
  Result := TJSONNumber.Create(CurToStrInv(AValue));
end;

initialization
  InvSettings := TFormatSettings.Invariant;

end.
