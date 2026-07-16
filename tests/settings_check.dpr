{ Проверка слоя настроек: круговорот через реестр (с обфускацией секрета)
  и миграция со старого формата v1 (плоский APIKey).

  Тест работает с боевой веткой HKCU\Software\Paloma365\API UDSGame
  и в конце удаляет её за собой. }
program settings_check;

{$APPTYPE CONSOLE}

uses
  System.SysUtils,
  System.Win.Registry,
  Winapi.Windows,
  Uds.Types,
  Uds.Client,
  Uds.Settings;

const
  LEGACY_KEY = 'a6136d8d4ee31469d020a7e3f85960982a0031b9816495b7f3f3ab1c8b58763b';
  NEW_KEY = 'ZDk1MmE5NzMtODcxNi00YzIwLTllZDMtN2ZjM2NjOGI2YTMz';

var
  Failures: Integer = 0;

procedure Check(const AName: string; ACondition: Boolean);
begin
  if ACondition then
    Writeln('  ok   ', AName)
  else
  begin
    Inc(Failures);
    Writeln('  FAIL ', AName);
  end;
end;

function RawRegValue(const AName: string): string;
var
  Reg: TRegistry;
begin
  Result := '';
  Reg := TRegistry.Create(KEY_READ);
  try
    Reg.RootKey := HKEY_CURRENT_USER;
    if Reg.OpenKeyReadOnly(UDS_REG_PATH) and Reg.ValueExists(AName) then
      Result := Reg.ReadString(AName);
  finally
    Reg.Free;
  end;
end;

procedure DropKey;
var
  Reg: TRegistry;
begin
  Reg := TRegistry.Create;
  try
    Reg.RootKey := HKEY_CURRENT_USER;
    Reg.DeleteKey(UDS_REG_PATH);
  finally
    Reg.Free;
  end;
end;

procedure SeedLegacy;
var
  Reg: TRegistry;
begin
  Reg := TRegistry.Create;
  try
    Reg.RootKey := HKEY_CURRENT_USER;
    Reg.OpenKey(UDS_REG_PATH, True);
    Reg.WriteString('APIKey', LEGACY_KEY);
    Reg.WriteString('URL', '<зашифрованный v1 URL>');
  finally
    Reg.Free;
  end;
end;

var
  Loaded, ToSave: TUdsSettings;
  Sample: string;
begin
  DropKey;

  Writeln('обфускация без потерь');
  for Sample in ['', 'a', NEW_KEY, LEGACY_KEY, 'ключ с кириллицей и +/=',
    StringOfChar('Z', 300)] do
    Check(Format('round-trip, длина %d', [Length(Sample)]),
      Deobfuscate(Obfuscate(Sample)) = Sample);
  Check('обфусцированное не равно исходному', Obfuscate(NEW_KEY) <> NEW_KEY);

  Writeln('пустой реестр');
  Check('нужна настройка', TUdsSettingsStore.NeedsSetup);
  Loaded := TUdsSettingsStore.Load;
  Check('базовый URL по умолчанию = v2', Loaded.BaseUrl = UDS_BASE_URL);

  Writeln('миграция со старого формата v1');
  SeedLegacy;
  Loaded := TUdsSettingsStore.Load;
  Check('старый APIKey подхвачен', Loaded.ApiKey = LEGACY_KEY);
  Check('companyId пуст -> настройка всё равно нужна', not Loaded.IsComplete);
  Check('URL переключён на v2 (адрес v1 не тянем)', Loaded.BaseUrl = UDS_BASE_URL);

  Writeln('сохранение и чтение обратно');
  ToSave.Clear;
  ToSave.CompanyId := '123456';
  ToSave.ApiKey := NEW_KEY;
  ToSave.BaseUrl := UDS_BASE_URL;
  TUdsSettingsStore.Save(ToSave);

  Loaded := TUdsSettingsStore.Load;
  Check('companyId сохранился', Loaded.CompanyId = '123456');
  Check('apiKey расшифровался верно', Loaded.ApiKey = NEW_KEY);
  Check('baseUrl расшифровался верно', Loaded.BaseUrl = UDS_BASE_URL);
  Check('настройка больше не нужна', not TUdsSettingsStore.NeedsSetup);
  Check('в реестре ключ лежит не открытым текстом', RawRegValue('ApiKeyEnc') <> NEW_KEY);
  Check('legacy-значение APIKey удалено', RawRegValue('APIKey') = '');

  DropKey;
  Check('ветка реестра убрана за собой', TUdsSettingsStore.NeedsSetup);

  Writeln;
  if Failures = 0 then
    Writeln('ИТОГ: все проверки пройдены')
  else
    Writeln('ИТОГ: провалено проверок: ', Failures);
  ExitCode := Failures;
end.
