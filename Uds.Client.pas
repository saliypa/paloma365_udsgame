{ Транспорт к UDS Partner API v2.

  Отличия от версии под v1:
   * System.Net.HttpClient (WinHTTP) вместо Indy + OpenSSL: TLS берётся у
     системы, внешние libeay32/ssleay32 больше не нужны.
   * Basic base64(companyId:apiKey) вместо заголовка X-Api-Key.
   * Деньги считает сервер: cash для POST /operations берётся из ответа
     /operations/calc, вручную его считать нельзя (требование UDS).
   * У операции есть nonce — защита от повторного проведения, если ответ
     потерялся в сети.

  Разбор JSON вынесен в Uds.Mapper, здесь только HTTP. }
unit Uds.Client;

interface

uses
  System.SysUtils, System.Classes, System.JSON, System.Net.HttpClient,
  System.Net.URLClient, System.NetEncoding,
  Uds.Types, Uds.Mapper;

const
  /// <summary>Боевой адрес API v2. Меняется только для стенда.</summary>
  UDS_BASE_URL = 'https://api.uds.app/partner/v2';

type
  TUdsClient = class
  private
    FHttp: THTTPClient;
    FBaseUrl: string;
    FAuthHeader: string;
    function BuildHeaders(AWithBody: Boolean): TNetHeaders;
    /// <summary>Выполняет запрос и возвращает тело ответа. ABody = nil -> GET.
    ///  На ошибку API поднимает EUdsError, на сетевую — EUdsTransportError.</summary>
    function Send(const APath: string; ABody: TJSONObject): string;
  public
    constructor Create(const ACompanyId, AApiKey: string;
      const ABaseUrl: string = UDS_BASE_URL);
    destructor Destroy; override;

    /// <summary>GET /settings. Годится как проверка связи и правильности пары ключей.</summary>
    function GetSettings: TUdsCompanySettings;

    /// <summary>GET /customers/find — поиск клиента по коду на оплату.
    ///  Сразу отдаёт и расчёт покупки при списании 0 баллов.</summary>
    function FindCustomer(const ACode: string; const ATotal: Currency): TUdsFindResult;

    /// <summary>POST /operations/calc — сколько платить, если списать APoints баллов.
    ///  Идентифицируем по uid; ACode передаём для авторизации списания — calc его не тратит.</summary>
    function Calc(const ACode, AUid: string; const ATotal, APoints: Currency): TUdsPurchaseCalc;

    /// <summary>POST /operations — провести операцию. ACash обязан быть из Calc.</summary>
    function CreateOperation(const ACode, ACashierExternalId, AReceiptNumber,
      ANonce: string; const ATotal, ACash, APoints: Currency): TUdsOperation;

    property BaseUrl: string read FBaseUrl;
  end;

/// <summary>Свежий GUID для X-Origin-Request-Id и nonce.</summary>
function NewNonce: string;
/// <summary>Значение заголовка Authorization для пары companyId:apiKey.</summary>
function BasicAuthHeader(const ACompanyId, AApiKey: string): string;

implementation

uses
  System.DateUtils;

function NewNonce: string;
var
  G: TGUID;
begin
  if CreateGUID(G) <> S_OK then
    raise EUdsTransportError.Create('Не удалось сформировать идентификатор запроса');
  Result := GUIDToString(G).Trim(['{', '}']);
end;

function BasicAuthHeader(const ACompanyId, AApiKey: string): string;
var
  Base64: TBase64Encoding;
begin
  { CharsPerLine = 0 обязателен: TNetEncoding.Base64 по умолчанию переносит
    строку каждые 76 символов, а перевод строки внутри HTTP-заголовка ломает
    запрос. Ключи UDS длинные, до переноса доходит легко. }
  Base64 := TBase64Encoding.Create(0);
  try
    Result := 'Basic ' + Base64.Encode(ACompanyId + ':' + AApiKey);
  finally
    Base64.Free;
  end;
end;

function IsoTimestampUtc: string;
begin
  Result := DateToISO8601(TTimeZone.Local.ToUniversalTime(Now), True);
end;

{ TUdsClient }

constructor TUdsClient.Create(const ACompanyId, AApiKey, ABaseUrl: string);
begin
  inherited Create;

  FBaseUrl := ABaseUrl.TrimRight(['/']);
  if FBaseUrl = '' then
    FBaseUrl := UDS_BASE_URL;

  FAuthHeader := BasicAuthHeader(ACompanyId, AApiKey);

  FHttp := THTTPClient.Create;
  FHttp.ConnectionTimeout := 15000;
  FHttp.ResponseTimeout := 30000;
  FHttp.HandleRedirects := True;
  FHttp.AllowCookies := False;
  FHttp.UserAgent := 'Paloma365-UDS-Plugin/2.0';
end;

destructor TUdsClient.Destroy;
begin
  FHttp.Free;
  inherited;
end;

function TUdsClient.BuildHeaders(AWithBody: Boolean): TNetHeaders;
begin
  Result := [
    TNameValuePair.Create('Accept', 'application/json'),
    TNameValuePair.Create('Accept-Charset', 'utf-8'),
    TNameValuePair.Create('Authorization', FAuthHeader),
    TNameValuePair.Create('X-Origin-Request-Id', NewNonce),
    TNameValuePair.Create('X-Timestamp', IsoTimestampUtc)
  ];
  if AWithBody then
    Result := Result + [TNameValuePair.Create('Content-Type', 'application/json')];
end;

function TUdsClient.Send(const APath: string; ABody: TJSONObject): string;
var
  Response: IHTTPResponse;
  Source, Content: TStringStream;
begin
  Source := nil;
  Content := TStringStream.Create('', TEncoding.UTF8);
  try
    try
      if ABody <> nil then
      begin
        Source := TStringStream.Create(ABody.ToJSON, TEncoding.UTF8);
        Response := FHttp.Post(FBaseUrl + APath, Source, Content, BuildHeaders(True));
      end
      else
        Response := FHttp.Get(FBaseUrl + APath, Content, BuildHeaders(False));
    except
      { Обрыв связи, DNS, TLS, таймаут. Кассир должен увидеть «нет связи»,
        а не молчаливый сбой, как это было в версии на Indy. }
      on E: ENetException do
        raise EUdsTransportError.Create('Нет связи с сервером UDS: ' + E.Message);
      on E: ENetHTTPException do
        raise EUdsTransportError.Create('Нет связи с сервером UDS: ' + E.Message);
    end;

    Result := Content.DataString;

    if (Response.StatusCode < 200) or (Response.StatusCode >= 300) then
      raise TUdsMapper.ParseError(Result, Response.StatusCode);
  finally
    Content.Free;
    Source.Free;
  end;
end;

function TUdsClient.GetSettings: TUdsCompanySettings;
begin
  Result := TUdsMapper.ParseSettings(Send('/settings', nil));
end;

function TUdsClient.FindCustomer(const ACode: string; const ATotal: Currency): TUdsFindResult;
var
  Path: string;
begin
  Path := '/customers/find?code=' + TNetEncoding.URL.Encode(ACode) +
    '&total=' + CurToStrInv(ATotal);
  Result := TUdsMapper.ParseFind(Send(Path, nil));
end;

function TUdsClient.Calc(const ACode, AUid: string; const ATotal, APoints: Currency): TUdsPurchaseCalc;
var
  Body: TJSONObject;
begin
  Body := TUdsMapper.BuildCalcBody(ACode, AUid, ATotal, APoints);
  try
    Result := TUdsMapper.ParseCalc(Send('/operations/calc', Body));
  finally
    Body.Free;
  end;
end;

function TUdsClient.CreateOperation(const ACode, ACashierExternalId, AReceiptNumber,
  ANonce: string; const ATotal, ACash, APoints: Currency): TUdsOperation;
var
  Body: TJSONObject;
begin
  Body := TUdsMapper.BuildOperationBody(ACode, ACashierExternalId, AReceiptNumber,
    ANonce, ATotal, ACash, APoints);
  try
    Result := TUdsMapper.ParseOperation(Send('/operations', Body));
  finally
    Body.Free;
  end;
end;

end.
