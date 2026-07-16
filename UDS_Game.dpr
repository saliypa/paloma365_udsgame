{ Плагин лояльности UDS для кассы Paloma365.
  Работает с UDS Partner API v2 (https://docs.uds.app/).

  Экспортируемый контракт с кассой не менялся:
    MyPlugin              — инициализация плагина
    UDS_Game_SetLoginData — окно настроек
    Loyalty_IntMain       — провести операцию по чеку }
library UDS_Game;

uses
  Winapi.Windows,
  System.SysUtils,
  System.Classes,
  Vcl.Forms,
  UConst in 'UConst.pas',
  Uds.Types in 'Uds.Types.pas',
  Uds.Client in 'Uds.Client.pas',
  Uds.Settings in 'Uds.Settings.pas',
  UFunc in 'UFunc.pas',
  UFormPas in 'UFormPas.pas' {FormPas: TAdvMetroForm},
  UMainForm in 'UMainForm.pas' {MainForm};

{$R *.res}

/// <summary>Окно настроек: ID компании, API-ключ.</summary>
function IntSetLoginData(AppHandle: THandle): Boolean; stdcall;
begin
  //Result := False;
  try
    Application.Handle := AppHandle;
    FormPas := TFormPas.Create(Application);
    try
      FormPas.ShowModal;
      Result := True;
    finally
      FreeAndNil(FormPas);
    end;
  except
    Result := False;
  end;
end;

/// <summary>Основной сценарий: сумма чека + кассир -> сумма к оплате.</summary>
function IntMain(AppHandle: THandle; Total: string; Executor: string): TMyResultStrings; stdcall;
begin
  if MyFirstRun then
  begin
    IntSetLoginData(AppHandle);
    SetLength(Result, 2);
    Result[0] := sError;
    Result[1] := sFirstRun;
    Exit;
  end;

  Result := MyRunMain(AppHandle, Total, Executor);
end;

procedure MyPlugin0001(AppHandle: THandle); stdcall;
begin
  try
    MyName;
    Application.Handle := AppHandle;
  except
    // касса не должна падать из-за плагина
  end;
end;

exports
  MyPlugin0001 name 'MyPlugin',
  IntSetLoginData name 'UDS_Game_SetLoginData',
  IntMain name 'Loyalty_IntMain';

begin
end.
