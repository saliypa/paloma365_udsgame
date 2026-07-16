{ Настройки плагина в реестре: HKCU\Software\Paloma365\API UDSGame.

  Для API v2 одного API-ключа мало: Basic-авторизация требует пары
  companyId:apiKey. Поэтому здесь появился CompanyId — это ровно те данные,
  которых не хватало для переезда.

  Формат значений:
    CompanyId   (REG_SZ)  — не секрет, храним как есть
    ApiKeyEnc   (REG_SZ)  — обфусцированный API-ключ
    BaseUrlEnc  (REG_SZ)  — базовый URL (обычно v2 по умолчанию)

  Старый формат v1 (читаем для миграции, при сохранении убираем):
    APIKey (REG_SZ, открытым текстом), URL (REG_SZ, xebi)

  Две грабли, на которых легко поскользнуться:

  1. Имена значений в реестре РЕГИСТРОНЕЗАВИСИМЫ: 'ApiKey' и 'APIKey' — одно
     и то же значение. Поэтому новое имя намеренно другое (ApiKeyEnc), иначе
     запись нового ключа и удаление legacy затирают друг друга.

  2. MyCrypt.xebi гоняет данные через TStringStream в ANSI и на произвольных
     байтах теряет данные (base64-ключ после XOR не отображается в cp1251).
     Поэтому здесь своя обфускация: UTF-8 -> XOR -> Base64, без потерь и
     ASCII-безопасная для реестра.

  Важно: это ОБФУСКАЦИЯ, а не защита — ключ лежит в самом бинарнике. Она лишь
  прячет секрет от случайного взгляда в regedit и оставляет возможность
  копировать ветку реестра между кассами при массовой раскатке. Если нужна
  настоящая защита — есть DPAPI (CryptProtectData), но тогда реестр перестанет
  переноситься между пользователями и машинами. }
unit Uds.Settings;

interface

uses
  System.SysUtils, System.Classes, System.NetEncoding, System.Win.Registry,
  Winapi.Windows,
  Uds.Client;

type
  TUdsSettings = record
    CompanyId: string;
    ApiKey: string;
    BaseUrl: string;
    /// <summary>Хватает ли данных для обращения к API.</summary>
    function IsComplete: Boolean;
    procedure Clear;
  end;

  TUdsSettingsStore = class
  public
    class function Load: TUdsSettings; static;
    class procedure Save(const ASettings: TUdsSettings); static;
    /// <summary>True, если плагин ещё не настроен (нет companyId или ключа).</summary>
    class function NeedsSetup: Boolean; static;
  end;

const
  UDS_REG_PATH = '\Software\Paloma365\API UDSGame';

/// <summary>Обфускация секрета для реестра. Обратима, ASCII-безопасна.</summary>
function Obfuscate(const AValue: string): string;
function Deobfuscate(const AValue: string): string;

implementation

const
  OBFUSCATION_KEY = 'Paloma365.UDS.v2';

  REG_COMPANY_ID = 'CompanyId';
  REG_API_KEY = 'ApiKeyEnc';
  REG_BASE_URL = 'BaseUrlEnc';

  { Старые имена v1. 'APIKey' и 'ApiKeyEnc' различаются не только регистром —
    это принципиально, см. шапку модуля. }
  REG_LEGACY_API_KEY = 'APIKey';
  REG_LEGACY_URL = 'URL';

function XorBytes(const ABytes: TBytes): TBytes;
var
  Key: TBytes;
  I: Integer;
begin
  Key := TEncoding.UTF8.GetBytes(OBFUSCATION_KEY);
  SetLength(Result, Length(ABytes));
  for I := 0 to High(ABytes) do
    Result[I] := ABytes[I] xor Key[I mod Length(Key)] xor Byte(I);
end;

function Obfuscate(const AValue: string): string;
begin
  if AValue = '' then
    Exit('');
  Result := TNetEncoding.Base64.EncodeBytesToString(
    XorBytes(TEncoding.UTF8.GetBytes(AValue)));
  { Base64 у RTL умеет вставлять переводы строк — в реестре они не нужны. }
  Result := Result.Replace(#13, '').Replace(#10, '');
end;

function Deobfuscate(const AValue: string): string;
begin
  Result := '';
  if AValue = '' then
    Exit;
  try
    Result := TEncoding.UTF8.GetString(
      XorBytes(TNetEncoding.Base64.DecodeStringToBytes(AValue)));
  except
    { Мусор в реестре не должен ронять кассу — считаем, что настройки нет. }
    Result := '';
  end;
end;

{ TUdsSettings }

function TUdsSettings.IsComplete: Boolean;
begin
  Result := (Trim(CompanyId) <> '') and (Trim(ApiKey) <> '');
end;

procedure TUdsSettings.Clear;
begin
  Self := Default(TUdsSettings);
end;

{ TUdsSettingsStore }

class function TUdsSettingsStore.Load: TUdsSettings;
var
  Reg: TRegistry;
begin
  Result.Clear;
  Result.BaseUrl := UDS_BASE_URL;

  Reg := TRegistry.Create(KEY_READ);
  try
    Reg.RootKey := HKEY_CURRENT_USER;
    if not Reg.OpenKeyReadOnly(UDS_REG_PATH) then
      Exit;

    if Reg.ValueExists(REG_COMPANY_ID) then
      Result.CompanyId := Trim(Reg.ReadString(REG_COMPANY_ID));

    if Reg.ValueExists(REG_API_KEY) then
      Result.ApiKey := Trim(Deobfuscate(Reg.ReadString(REG_API_KEY)))
    else if Reg.ValueExists(REG_LEGACY_API_KEY) then
      { Миграция с v1: там ключ лежал открытым текстом. Секрет в UDS тот же,
        не хватало только companyId — кассир допишет его в окне настроек. }
      Result.ApiKey := Trim(Reg.ReadString(REG_LEGACY_API_KEY));

    if Reg.ValueExists(REG_BASE_URL) then
    begin
      Result.BaseUrl := Trim(Deobfuscate(Reg.ReadString(REG_BASE_URL)));
      if Result.BaseUrl = '' then
        Result.BaseUrl := UDS_BASE_URL;
    end;
    { Старый URL (v1) намеренно не читаем: на нём v2 не работает. }
  finally
    Reg.Free;
  end;
end;

class procedure TUdsSettingsStore.Save(const ASettings: TUdsSettings);
var
  Reg: TRegistry;
  Url: string;
begin
  Url := Trim(ASettings.BaseUrl);
  if Url = '' then
    Url := UDS_BASE_URL;

  Reg := TRegistry.Create(KEY_READ or KEY_WRITE);
  try
    Reg.RootKey := HKEY_CURRENT_USER;
    if not Reg.OpenKey(UDS_REG_PATH, True) then
      raise Exception.Create('Не удалось открыть настройки в реестре');

    Reg.WriteString(REG_COMPANY_ID, Trim(ASettings.CompanyId));
    Reg.WriteString(REG_API_KEY, Obfuscate(Trim(ASettings.ApiKey)));
    Reg.WriteString(REG_BASE_URL, Obfuscate(Url));

    { Убираем следы v1: открытый ключ в реестре хранить незачем. }
    if Reg.ValueExists(REG_LEGACY_API_KEY) then
      Reg.DeleteValue(REG_LEGACY_API_KEY);
    if Reg.ValueExists(REG_LEGACY_URL) then
      Reg.DeleteValue(REG_LEGACY_URL);
  finally
    Reg.Free;
  end;
end;

class function TUdsSettingsStore.NeedsSetup: Boolean;
begin
  Result := not Load.IsComplete;
end;

end.
