{ Склейка между кассой Paloma365 и клиентом UDS v2.
  Здесь только скучные обязанности: путь к DLL, версия, разбор суммы чека
  и возврат результата в виде TMyResultStrings, который ждёт касса. }
unit UFunc;

interface

uses
  Winapi.Windows, System.SysUtils, Vcl.Forms,
  UConst, Uds.Types, Uds.Client, Uds.Settings;

function My_Dll_Path: string; stdcall;
function MyGetVersion(const APluginName: string): string;
function MyName: string;
function MyParent: Boolean; stdcall;

/// <summary>Плагин ещё не настроен (нет companyId или API-ключа).</summary>
function MyFirstRun: Boolean;

/// <summary>Клиент UDS с настройками из реестра. Вызывающий владеет объектом.</summary>
function CreateUdsClient: TUdsClient;

/// <summary>Сумма чека из строки: касса может прислать и с запятой, и с точкой.</summary>
function ParseMoney(const AValue: string): Currency;

/// <summary>Основной сценарий: показать экран кассира и вернуть результат.</summary>
function MyRunMain(AppHandle: THandle; const ATotal, AExecutor: string): TMyResultStrings; stdcall;

var
  Mutex: THandle;

implementation

uses
  UMainForm;

function My_Dll_Path: string; stdcall;
var
  FileName: array [0 .. MAX_PATH] of Char;
begin
  try
    FillChar(FileName, SizeOf(FileName), #0);
    GetModuleFileName(hInstance, FileName, Length(FileName));
    Result := FileName;
  except
    Result := '';
  end;
end;

function MyGetVersion(const APluginName: string): string;
var
  Size, Dummy: DWORD;
  Buffer: TBytes;
  FixedInfo: PVSFixedFileInfo;
  Len: UINT;
begin
  Result := '';
  if APluginName = '' then
    Exit;

  Size := GetFileVersionInfoSize(PChar(APluginName), Dummy);
  if Size = 0 then
    Exit;

  SetLength(Buffer, Size);
  if not GetFileVersionInfo(PChar(APluginName), 0, Size, Buffer) then
    Exit;
  if not VerQueryValue(Buffer, '\', Pointer(FixedInfo), Len) then
    Exit;

  Result := Format('%d.%d.%d.%d', [
    HiWord(FixedInfo.dwFileVersionMS), LoWord(FixedInfo.dwFileVersionMS),
    HiWord(FixedInfo.dwFileVersionLS), LoWord(FixedInfo.dwFileVersionLS)]);
end;

function MyName: string;
begin
  Result := sMyVersion + ' (' + MyGetVersion(My_Dll_Path) + ')';
end;

function MyParent: Boolean; stdcall;
begin
  Result := False;
  try
    Mutex := CreateMutex(nil, False, 'paloma_win.exe');
    if Mutex <> 0 then
      Result := GetLastError = ERROR_ALREADY_EXISTS;
  except
    Result := False;
  end;
end;

function MyFirstRun: Boolean;
begin
  Result := TUdsSettingsStore.NeedsSetup;
end;

function CreateUdsClient: TUdsClient;
var
  Saved: TUdsSettings;
begin
  Saved := TUdsSettingsStore.Load;
  if not Saved.IsComplete then
    raise EUdsTransportError.Create(sFirstRun);
  Result := TUdsClient.Create(Saved.CompanyId, Saved.ApiKey, Saved.BaseUrl);
end;

function ParseMoney(const AValue: string): Currency;
var
  S: string;
begin
  S := Trim(AValue);
  if S = '' then
    raise EConvertError.Create(sNoMoney);

  { Касса может прислать сумму и с запятой (русская локаль), и с точкой.
    Приводим к одному виду и разбираем без оглядки на локаль. }
  S := StringReplace(S, ',', '.', [rfReplaceAll]);
  Result := StrToCurr(S, TFormatSettings.Invariant);
end;

function MyRunMain(AppHandle: THandle; const ATotal, AExecutor: string): TMyResultStrings; stdcall;
var
  Total, Cash: Currency;
  ErrorText: string;
begin
  SetLength(Result, 2);
  Result[0] := sError;
  Result[1] := sError;

  try
    Application.Handle := AppHandle;

    try
      Total := ParseMoney(ATotal);
    except
      Result[1] := sNoMoney;
      Exit;
    end;

    if Total <= 0 then
    begin
      Result[1] := sNoMoney;
      Exit;
    end;

    if TMainForm.Execute(Total, AExecutor, Cash, ErrorText) then
    begin
      Result[0] := sOK;
      { Кассе отдаём сумму в её локали — так же, как это делала версия под v1. }
      Result[1] := CurrToStr(Cash);
    end
    else
      Result[1] := ErrorText;
  except
    on E: Exception do
      Result[1] := E.Message;
  end;
end;

initialization
  if not MyParent then
  begin
    Application.MessageBox('Не является плагином Paloma365!', 'Ошибка запуска', MB_ICONWARNING);
    Application.Terminate;
  end;

finalization
  if Mutex <> 0 then
    CloseHandle(Mutex);

end.
