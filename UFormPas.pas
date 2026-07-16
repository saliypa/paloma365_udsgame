{ Окно настроек плагина.

  Для API v2 одного API-ключа мало: Basic-авторизация требует пары
  companyId:apiKey. Поэтому здесь появилось поле «ID компании» —
  это единственные данные, которых не хватало для переезда на v2.

  Edit5 (базовый URL) оставлен скрытым: v2 живёт на фиксированном адресе,
  поле нужно только для отладки/стенда. }
unit UFormPas;

interface

uses
  Winapi.Windows, System.SysUtils, System.Classes, System.UITypes,
  Vcl.Graphics, Vcl.Controls, Vcl.Forms, Vcl.Dialogs, Vcl.StdCtrls, Vcl.ExtCtrls,
  AdvMetroForm, AdvPanel, AdvGlowButton, AdvEdit, AdvAppStyler, AdvGDIPicture,
  GDIPPictureContainer, AdvSmoothButton, AdvSmoothPanel, CalcEdit, RTFLabel,
  System.ImageList, Vcl.ImgList;

type
  TFormPas = class(TAdvMetroForm)
    Panel1: TPanel;
    AdvGlowButton1: TAdvSmoothButton;
    AdvGlowButton3: TAdvSmoothButton;
    Edit4: TAdvEdit;
    lbl1: TLabel;
    Edit5: TEdit;
    lblCompanyId: TLabel;
    edCompanyId: TAdvEdit;
    procedure AdvMetroFormCreate(Sender: TObject);
    procedure AdvMetroFormShow(Sender: TObject);
    procedure ButtonMySQLClick(Sender: TObject);
    procedure pnl_nextClick(Sender: TObject);
  private
    function CollectSettings: Boolean;
  public
  end;

var
  FormPas: TFormPas;

implementation

uses
  UConst, UFunc, Uds.Types, Uds.Client, Uds.Settings;

{$R *.dfm}

procedure TFormPas.AdvMetroFormCreate(Sender: TObject);
begin
  ClientWidth := 307;
  ClientHeight := 226;
  Top := (Screen.Height - Height) div 2;
  Left := (Screen.Width - Width) div 2;
  Caption := sCompany + UFunc.MyName;
  AdvGlowButton3.Caption := sTestStart;
end;

procedure TFormPas.AdvMetroFormShow(Sender: TObject);
var
  Saved: TUdsSettings;
begin
  Saved := TUdsSettingsStore.Load;
  edCompanyId.Text := Saved.CompanyId;
  Edit4.Text := Saved.ApiKey;
  Edit5.Text := Saved.BaseUrl;
end;

function TFormPas.CollectSettings: Boolean;
begin
  Result := False;

  if edCompanyId.Text.Trim = '' then
  begin
    MessageDlg('Укажите ID компании', mtWarning, [mbOK], 0);
    if edCompanyId.CanFocus then
      edCompanyId.SetFocus;
    Exit;
  end;

  if Edit4.Text.Trim = '' then
  begin
    MessageDlg('Укажите API-ключ', mtWarning, [mbOK], 0);
    if Edit4.CanFocus then
      Edit4.SetFocus;
    Exit;
  end;

  Result := True;
end;

{ Кнопка «Тест связи»: реально дёргаем GET /settings — это разом проверяет
  и сеть, и корректность пары companyId:apiKey. }
procedure TFormPas.pnl_nextClick(Sender: TObject);
var
  UdsClient: TUdsClient;
  CompanySettings: TUdsCompanySettings;
begin
  if not CollectSettings then
    Exit;

  Screen.Cursor := crHourGlass;
  try
    UdsClient := TUdsClient.Create(Trim(edCompanyId.Text), Trim(Edit4.Text),
      Trim(Edit5.Text));
    try
      CompanySettings := UdsClient.GetSettings;
      AdvGlowButton3.Caption := sTestGood + ': ' + CompanySettings.Name;
    finally
      UdsClient.Free;
    end;
  except
    on E: EUdsError do
      AdvGlowButton3.Caption := sTestError + ': ' + E.UserMessage;
    on E: Exception do
      AdvGlowButton3.Caption := sTestError + ': ' + E.Message;
  end;
  Screen.Cursor := crDefault;
end;

procedure TFormPas.ButtonMySQLClick(Sender: TObject);
var
  Edited: TUdsSettings;
begin
  if not CollectSettings then
    Exit;

  Edited.Clear;
  Edited.CompanyId := Trim(edCompanyId.Text);
  Edited.ApiKey := Trim(Edit4.Text);
  Edited.BaseUrl := Trim(Edit5.Text);

  try
    TUdsSettingsStore.Save(Edited);
    MessageDlg(sSaveOK, mtInformation, [mbOK], 0);
    Close;
  except
    on E: Exception do
      MessageDlg('Не удалось сохранить настройки: ' + E.Message, mtError, [mbOK], 0);
  end;
end;

end.
