{ Экран кассира.

  Главное отличие от версии под API v1: плагин больше НЕ считает скидку сам.
  UDS требует, чтобы cash для POST /operations был получен из POST /operations/calc
  («не рассчитывайте его вручную»), поэтому весь прежний CashPurchaseCalc удалён,
  а суммы берутся из ответа сервера.

  Идентификация клиента: код на оплату вводится один раз (GET /customers/find),
  дальше пересчёт идёт по uid — так одноразовый код не «сгорает» на промежуточных
  пересчётах, и только финальная операция проводится по коду. }
unit UMainForm;

interface

uses
  Winapi.Windows, Winapi.Messages, System.SysUtils, System.Classes, System.Math,
  System.UITypes,
  Vcl.Graphics, Vcl.Controls, Vcl.Forms, Vcl.Dialogs, Vcl.ExtCtrls, Vcl.StdCtrls,
  Vcl.Buttons, Vcl.Imaging.pngimage,
  AdvSmoothTouchKeyBoard, AdvAppStyler, AdvSmoothButton, AdvPanel, AdvGroupBox,
  AdvEdit, PictureContainer, AdvLabel,
  Uds.Types, Uds.Client;

type
  TMainForm = class(TForm)
    GroupBox1: TAdvGroupBox;
    LabelTotal: TLabel;
    PanelBack: TAdvPanel;
    Panel2: TAdvPanel;
    Panel3: TAdvPanel;
    Label4: TLabel;
    btn_cancel: TAdvSmoothButton;
    AdvPanelStyler1: TAdvPanelStyler;
    AdvPanel1: TAdvPanel;
    pnl_calc: TAdvPanel;
    Label2: TAdvLabel;
    edt_result: TAdvEdit;
    KeyButton3: TAdvPanel;
    btn1: TSpeedButton;
    KeyButton2: TAdvPanel;
    btn2: TSpeedButton;
    KeyButton1: TAdvPanel;
    btn3: TSpeedButton;
    KeyButton10: TAdvPanel;
    btn5: TSpeedButton;
    KeyButton6: TAdvPanel;
    btn6: TSpeedButton;
    KeyButton9: TAdvPanel;
    btn7: TSpeedButton;
    KeyButton4: TAdvPanel;
    btn8: TSpeedButton;
    KeyButton5: TAdvPanel;
    btn9: TSpeedButton;
    KeyButton8: TAdvPanel;
    btn10: TSpeedButton;
    KeyButton7: TAdvPanel;
    btn11: TSpeedButton;
    KeyButton11: TAdvPanel;
    btn12: TSpeedButton;
    KeyButton14: TAdvPanel;
    btn13: TSpeedButton;
    KeyButton13: TAdvPanel;
    btn14: TSpeedButton;
    btn_pay: TAdvSmoothButton;
    lbl1: TLabel;
    Panel1: TPanel;
    Panel4: TPanel;
    Label1: TLabel;
    Panel16: TPanel;
    btn_up_scroll: TAdvSmoothButton;
    btn_down_scroll: TAdvSmoothButton;
    Label5: TLabel;
    LabelCash: TLabel;
    PanelRight: TPanel;
    Panel5: TPanel;
    Label3: TLabel;
    LabelFIO: TLabel;
    LabelScores2: TLabel;
    Label9: TLabel;
    LabelBallCanT: TLabel;
    LabelBallCan: TLabel;
    PictureContainer1: TPictureContainer;
    SpinEdit1: TAdvEdit;
    Label6: TLabel;
    LabelIncrement: TLabel;
    procedure FormCreate(Sender: TObject);
    procedure FormShow(Sender: TObject);
    procedure FormActivate(Sender: TObject);
    procedure FormResize(Sender: TObject);
    procedure btn11Click(Sender: TObject);
    procedure btn_cancelClick(Sender: TObject);
    procedure btn_payClick(Sender: TObject);
    procedure btn_up_scrollClick(Sender: TObject);
    procedure btn_down_scrollClick(Sender: TObject);
    procedure edt_resultKeyPress(Sender: TObject; var Key: Char);
    procedure SpinEdit1KeyUp(Sender: TObject; var Key: Word; Shift: TShiftState);
  private
    FClient: TUdsClient;
    FTotal: Currency;
    FCashier: string;
    FCode: string;
    FNonce: string;
    FCustomer: TUdsCustomer;
    FCalc: TUdsPurchaseCalc;
    FMaxPoints: Currency;
    FPoints: Currency;
    FStep: Currency;
    FCalcTimer: TTimer;
    FSuccess: Boolean;
    FError: string;
    FCash: Currency;

    procedure KeyPress2(AKey: Integer);
    function KeyPanels: TArray<TAdvPanel>;
    procedure StyleKeypad;
    procedure LayoutKeypad;
    procedure LookupCustomer;
    procedure SetPoints(const AValue: Currency);
    procedure ScheduleRecalc;
    procedure DoRecalc(Sender: TObject);
    procedure Recalc;
    procedure RefreshCustomerView;
    procedure RefreshMoneyView;
    procedure ShowCustomerPanel(AVisible: Boolean);
    procedure HandleApiError(E: Exception);
    procedure ResetCustomer;
    function Busy(AValue: Boolean): Boolean;
  public
    destructor Destroy; override;
    /// <summary>Провести операцию. True — операция проведена, ACash — сумма к оплате.</summary>
    class function Execute(const ATotal: Currency; const ACashier: string;
      out ACash: Currency; out AError: string): Boolean;
  end;

var
  MainForm: TMainForm;

implementation

uses
  UConst, UFunc;

{$R *.dfm}

const
  { Пересчёт на сервере — сетевой вызов, поэтому не дёргаем его на каждое
    нажатие, а ждём, пока кассир перестанет крутить значение. }
  RECALC_DELAY_MS = 350;

  { Оформление клавиш — как в примере из Trash: плоская светло-серая заливка
    без градиента и шрифт Segoe UI вместо устаревшего Arial. }
  KEY_FACE_COLOR = TColor(16184563); // #F3F4F6, тот же цвет, что и в образце
  KEY_FONT_NAME  = 'Segoe UI';

class function TMainForm.Execute(const ATotal: Currency; const ACashier: string;
  out ACash: Currency; out AError: string): Boolean;
var
  Form: TMainForm;
begin
  ACash := 0;
  AError := sError;

  Form := TMainForm.Create(Application);
  try
    Form.FTotal := ATotal;
    Form.FCashier := ACashier;
    Form.ShowModal;

    Result := Form.FSuccess;
    ACash := Form.FCash;
    AError := Form.FError;
  finally
    Form.Free;
  end;
end;

destructor TMainForm.Destroy;
begin
  FClient.Free;
  inherited;
end;

procedure TMainForm.FormCreate(Sender: TObject);
begin
  FSuccess := False;
  FError := sCancelled;

  FCalcTimer := TTimer.Create(Self);
  FCalcTimer.Enabled := False;
  FCalcTimer.Interval := RECALC_DELAY_MS;
  FCalcTimer.OnTimer := DoRecalc;
end;

procedure TMainForm.FormShow(Sender: TObject);
begin
  { OnResize у этой borderless-формы фиксированного размера может не сработать,
    поэтому раскладку и оформление клавиатуры задаём явно при показе. }
  StyleKeypad;
  LayoutKeypad;

  LabelTotal.Caption := CurrToStr(FTotal);
  ShowCustomerPanel(False);
  ResetCustomer;

  try
    FClient := CreateUdsClient;
  except
    on E: Exception do
    begin
      FError := E.Message;
      MessageDlg(FError, mtError, [mbOK], 0);
      Close;
      Exit;
    end;
  end;

  if edt_result.CanFocus then
    edt_result.SetFocus;
end;

procedure TMainForm.FormActivate(Sender: TObject);
begin
  if edt_result.CanFocus then
  begin
    edt_result.SetFocus;
    edt_result.SelStart := Length(edt_result.Text);
    edt_result.SelLength := 0;
  end;
end;

procedure TMainForm.ResetCustomer;
begin
  FCode := '';
  { Идемпотентность: nonce привязан к конкретной операции — к паре «клиент +
    число списываемых баллов». Повтор после потери ответа в сети идёт с тем же
    nonce и возвращает ту же операцию (UDS дедуплицирует по нему), а не проводит
    вторую. Обновляется здесь (новый клиент = новый чек) и в SetPoints. }
  FNonce := NewNonce;
  FCustomer.Clear;
  FCalc.Clear;
  FMaxPoints := 0;
  FPoints := 0;
  FStep := 1;
  FCash := FTotal;
end;

function TMainForm.Busy(AValue: Boolean): Boolean;
begin
  if AValue then
    Screen.Cursor := crHourGlass
  else
    Screen.Cursor := crDefault;
  Enabled := not AValue;
  Application.ProcessMessages;
  Result := AValue;
end;

procedure TMainForm.HandleApiError(E: Exception);
begin
  if E is EUdsError then
    MessageDlg(EUdsError(E).UserMessage, mtWarning, [mbOK], 0)
  else
    MessageDlg(E.Message, mtError, [mbOK], 0);
end;

{ Шаг спиннера. В v2 нет понятия «шаг списания» — сервер отдаёт только потолок
  maxPoints. Оставляем привычный кассиру шаг в 1% чека, но не меньше 1 балла. }
procedure TMainForm.LookupCustomer;
var
  Find: TUdsFindResult;
begin
  if edt_result.Text.Trim = '' then
    Exit;

  Busy(True);
  try
    ResetCustomer;
    try
      Find := FClient.FindCustomer(edt_result.Text.Trim, FTotal);
    except
      on E: Exception do
      begin
        ShowCustomerPanel(False);
        HandleApiError(E);
        Exit;
      end;
    end;

    if Find.Action <> paPurchase then
    begin
      ShowCustomerPanel(False);
      MessageDlg(sNotPurchaseCode, mtWarning, [mbOK], 0);
      Exit;
    end;

    FCode := edt_result.Text.Trim;
    FCustomer := Find.Customer;
    FCalc := Find.Purchase;
    FMaxPoints := FloorPoints(Find.Purchase.MaxPoints);
    FPoints := 0;
    FStep := Max(1, Int(FTotal / 100));
    FCash := Find.Purchase.Cash;

    { GET /customers/find отдаёт расчёт с УЖЕ применённым списанием (points<>0),
      а спиннер при этом стоит на 0 — «Итого» показывало сумму со списанием,
      которого кассир не запрашивал. Считать cash самим нельзя (требование UDS),
      поэтому спрашиваем у сервера расчёт для нулевого списания — ровно то же,
      что происходило при ручном перенаборе «0» в поле «Списать». }
    if FCalc.Points <> 0 then
      try
        FCalc := FClient.Calc(FCode, FCustomer.Uid, FTotal, 0);
        FCash := FCalc.Cash;
      except
        on E: Exception do
        begin
          ShowCustomerPanel(False);
          HandleApiError(E);
          Exit;
        end;
      end;

    ShowCustomerPanel(True);
    RefreshCustomerView;
    RefreshMoneyView;
  finally
    Busy(False);
  end;
end;

procedure TMainForm.SetPoints(const AValue: Currency);
var
  V: Currency;
begin
  V := FloorPoints(AValue);
  if V < 0 then
    V := 0;
  if V > FMaxPoints then
    V := FMaxPoints;

  { Другое число баллов — это другая операция, значит нужен и новый nonce.
    Иначе так: «Оплатить» -> ответ потерялся -> кассир поменял баллы -> «Оплатить»
    ещё раз -> UDS по старому nonce возвращает ПЕРВУЮ операцию, а касса получает
    сумму, которой кассир на экране не видел. Повтор без изменений идёт с тем же
    nonce — там дедупликация как раз и нужна. }
  if V <> FPoints then
    FNonce := NewNonce;

  FPoints := V;
  SpinEdit1.Text := CurrToStr(FPoints);
  ScheduleRecalc;
end;

procedure TMainForm.ScheduleRecalc;
begin
  FCalcTimer.Enabled := False;
  FCalcTimer.Enabled := True;
end;

procedure TMainForm.DoRecalc(Sender: TObject);
begin
  FCalcTimer.Enabled := False;
  Recalc;
end;

{ Пересчёт идёт по uid, но с передачей кода на оплату: код авторизует списание
  баллов (без него сервер вернёт maxPoints=0 и cash без скидки), а calc его НЕ
  расходует — одноразовый код тратит только POST /operations. }
procedure TMainForm.Recalc;
begin
  if FCustomer.Uid = '' then
    Exit;

  Busy(True);
  try
    try
      FCalc := FClient.Calc(FCode, FCustomer.Uid, FTotal, FPoints);
      FCash := FCalc.Cash;
      RefreshMoneyView;
      RefreshCustomerView;
    except
      on E: Exception do
        HandleApiError(E);
    end;
  finally
    Busy(False);
  end;
end;

procedure TMainForm.RefreshCustomerView;
begin
  LabelFIO.Caption := FCustomer.DisplayName;
  Label9.Caption := sCaptionScores;
  LabelScores2.Caption := CurrToStr(FloorPoints(FCustomer.Points) - FPoints);

  LabelBallCanT.Caption := sCaptionMaxDiscount;
  LabelBallCan.Caption := CurrToStr(FMaxPoints);
  LabelIncrement.Caption := CurrToStr(FStep);
end;

procedure TMainForm.RefreshMoneyView;
begin
  LabelCash.Caption := CurrToStr(FCash);
  SpinEdit1.Text := CurrToStr(FPoints);
end;

procedure TMainForm.ShowCustomerPanel(AVisible: Boolean);
begin
  GroupBox1.Visible := AVisible;
end;

procedure TMainForm.btn_up_scrollClick(Sender: TObject);
begin
  SetPoints(FPoints + FStep);
end;

procedure TMainForm.btn_down_scrollClick(Sender: TObject);
begin
  SetPoints(FPoints - FStep);
end;

procedure TMainForm.SpinEdit1KeyUp(Sender: TObject; var Key: Word; Shift: TShiftState);
var
  V: Currency;
begin
  if TryStrToCurr(SpinEdit1.Text.Trim, V) then
    SetPoints(V)
  else if SpinEdit1.Text.Trim = '' then
    SetPoints(0);
end;

procedure TMainForm.edt_resultKeyPress(Sender: TObject; var Key: Char);
begin
  if Key = #13 then
  begin
    Key := #0;
    LookupCustomer;
  end;
end;

{ Финальное проведение операции.

  Перед POST /operations делаем свежий calc: между вводом кода и нажатием
  «Оплатить» баланс клиента мог измениться, а отправлять устаревший cash нельзя.
  nonce защищает от двойного проведения, если ответ потеряется в сети. }
procedure TMainForm.btn_payClick(Sender: TObject);
var
  Operation: TUdsOperation;
  Fresh: TUdsPurchaseCalc;
begin
  if FCustomer.Uid = '' then
  begin
    MessageDlg(sNoCustomer, mtWarning, [mbOK], 0);
    Exit;
  end;

  FCalcTimer.Enabled := False;

  Busy(True);
  try
    try
      Fresh := FClient.Calc(FCode, FCustomer.Uid, FTotal, FPoints);

      Operation := FClient.CreateOperation(FCode, FCashier, '', FNonce,
        FTotal, Fresh.Cash, FPoints);

      FCash := Operation.Cash;
      FSuccess := True;
      FError := '';
    except
      on E: Exception do
      begin
        HandleApiError(E);
        Exit;
      end;
    end;
  finally
    Busy(False);
  end;

  Close;
end;

procedure TMainForm.btn_cancelClick(Sender: TObject);
begin
  FSuccess := False;
  FError := sCancelled;
  Close;
end;

procedure TMainForm.btn11Click(Sender: TObject);
begin
  KeyPress2((Sender as TSpeedButton).Tag);
end;

{ Экранная клавиатура. Tag кнопки: 0..9 — цифра, -1 — забой, -2 — очистить,
  13 — Enter. }
procedure TMainForm.KeyPress2(AKey: Integer);

  function ActiveEdit: TAdvEdit;
  begin
    if ActiveControl is TAdvEdit then
      Result := TAdvEdit(ActiveControl)
    else
      Result := nil;
  end;

  procedure Commit(AEdit: TAdvEdit);
  var
    V: Currency;
  begin
    if AEdit = edt_result then
      LookupCustomer
    else if AEdit = SpinEdit1 then
    begin
      if TryStrToCurr(SpinEdit1.Text.Trim, V) then
        SetPoints(V);
    end;
  end;

var
  Edit: TAdvEdit;
  S: string;
begin
  { «Подтвердить» при пустом поле кода = просто закрыть окно без проведения
    операции. Возвращаем успех без ошибки и без изменения данных: баллы не
    списываем, операцию в UDS не создаём, cash остаётся равным сумме чека —
    касса получает sOK и полную сумму к оплате, а не «операция прервана».
    Проверяем до разбора активного поля, чтобы сработало при любом фокусе. }
  if (AKey = 13) and (edt_result.Text.Trim = '') then
  begin
    FSuccess := True;
    FError := '';
    FCash := FTotal;
    Close;
    Exit;
  end;

  Edit := ActiveEdit;
  if Edit = nil then
    Exit;

  case AKey of
    0 .. 9:
      Edit.Text := Edit.Text + AKey.ToString;
    -1:
      begin
        S := Edit.Text;
        Delete(S, Length(S), 1);
        Edit.Text := S;
      end;
    -2:
      Edit.Text := '';
    13:
      begin
        Commit(Edit);
        Exit;
      end;
  end;

  Edit.SelStart := Length(Edit.Text);
  Edit.SelLength := 0;

  { Значение баллов правим на лету, чтобы кассир сразу видел сумму. }
  if Edit = SpinEdit1 then
    Commit(Edit);
end;

procedure TMainForm.FormResize(Sender: TObject);
begin
  LayoutKeypad;
end;

{ Все клавиши клавиатуры — для единого оформления. }
function TMainForm.KeyPanels: TArray<TAdvPanel>;
begin
  Result := [KeyButton1, KeyButton2, KeyButton3,
             KeyButton4, KeyButton5, KeyButton6,
             KeyButton7, KeyButton8, KeyButton9,
             KeyButton10, KeyButton11,
             KeyButton13, KeyButton14];
end;

{ Плоское светло-серое оформление клавиш из примера Trash. Задаём кодом, а не в
  .dfm, чтобы одинаково перекрасить все клавиши одним местом. }
procedure TMainForm.StyleKeypad;
var
  Key: TAdvPanel;
begin
  for Key in KeyPanels do
  begin
    Key.Font.Name := KEY_FONT_NAME;

    { KeyButton13 — акцентная кнопка «Подтвердить», у неё свой синий цвет из dfm. }
    if Key = KeyButton13 then
      Continue;

    Key.Color := KEY_FACE_COLOR;
    Key.ColorTo := KEY_FACE_COLOR;
    Key.ColorMirror := KEY_FACE_COLOR;
    Key.ColorMirrorTo := KEY_FACE_COLOR;
  end;
end;

{ Раскладка клавиатуры по сетке 3×5. Размеры берём у самой панели pnl_calc,
  поэтому сетка перестраивается под её текущий размер — это и есть «динамическая»
  расстановка вместо жёстких координат из .dfm.

  Цифры 1–9 — сетка 3×3, ниже два ряда по две клавиши: слева узкая (⌫ / очистить),
  справа широкая на две колонки («0» и «Подтвердить»). }
procedure TMainForm.LayoutKeypad;
const
  Margin = 2; // отступ от краёв панели
  Gap = 1;    // зазор между клавишами — как в образце, кнопки почти вплотную
  Cols = 3;
  Rows = 5;
var
  Digits: TArray<TAdvPanel>;
  AreaTop, AreaW, AreaH, BtnW, BtnH, WideW: Integer;
  Row4Top, Row5Top: Integer;
  I, Row, Col: Integer;
begin
  { Поле ввода и подпись занимают верх панели — сетка идёт под ними. }
  AreaTop := edt_result.Top + edt_result.Height + Label2.Height + Margin;
  AreaW := pnl_calc.ClientWidth - 2 * Margin;
  AreaH := pnl_calc.ClientHeight - AreaTop - Margin;
  if (AreaW <= 0) or (AreaH <= 0) then
    Exit;

  BtnW := (AreaW - (Cols - 1) * Gap) div Cols;
  BtnH := (AreaH - (Rows - 1) * Gap) div Rows;
  WideW := AreaW - BtnW - Gap; // клавиша на две колонки

  { Цифры 7 8 9 / 4 5 6 / 1 2 3 — сетка 3×3. }
  Digits := [KeyButton1, KeyButton2, KeyButton3,
             KeyButton4, KeyButton5, KeyButton6,
             KeyButton7, KeyButton8, KeyButton9];
  for I := 0 to High(Digits) do
  begin
    Row := I div Cols;
    Col := I mod Cols;
    Digits[I].Left := Margin + Col * (BtnW + Gap);
    Digits[I].Top := AreaTop + Row * (BtnH + Gap);
    Digits[I].Width := BtnW;
    Digits[I].Height := BtnH;
  end;

  Row4Top := AreaTop + 3 * (BtnH + Gap);
  Row5Top := AreaTop + 4 * (BtnH + Gap);

  { Ряд 4: слева узкий «стереть» (⌫), справа широкий «0». }
  KeyButton10.Left := Margin;
  KeyButton10.Top := Row4Top;
  KeyButton10.Width := BtnW;
  KeyButton10.Height := BtnH;

  KeyButton11.Left := Margin + BtnW + Gap;
  KeyButton11.Top := Row4Top;
  KeyButton11.Width := WideW;
  KeyButton11.Height := BtnH;

  { Ряд 5: слева узкая «очистить», справа широкий «Подтвердить». }
  KeyButton14.Left := Margin;
  KeyButton14.Top := Row5Top;
  KeyButton14.Width := BtnW;
  KeyButton14.Height := BtnH;

  KeyButton13.Left := Margin + BtnW + Gap;
  KeyButton13.Top := Row5Top;
  KeyButton13.Width := WideW;
  KeyButton13.Height := BtnH;
end;

end.
