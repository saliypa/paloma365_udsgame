{ Проверяет, что обе формы стримятся из DFM без ошибок.

  Создание формы — это и есть загрузка DFM, поэтому здесь ловятся классические
  поломки ручной правки .dfm: привязка к несуществующему обработчику,
  неизвестное свойство, отсутствующий компонент. Формы не показываются. }
program dfm_check;

{$APPTYPE CONSOLE}

uses
  PreMutex in 'PreMutex.pas',
  System.SysUtils,
  Vcl.Forms,
  UConst,
  Uds.Types,
  Uds.Client,
  Uds.Settings,
  UFunc,
  UFormPas,
  UMainForm;

var
  Failures: Integer = 0;
  FormSettings: TFormPas;
  FormCashier: TMainForm;
begin
  Application.Initialize;

  try
    FormSettings := TFormPas.Create(nil);
    try
      Writeln(Format('  ok   TFormPas   (companyId="%s", длина ключа=%d, url="%s")',
        [FormSettings.edCompanyId.Text, Length(FormSettings.Edit4.Text),
         FormSettings.Edit5.Text]));
    finally
      FormSettings.Free;
    end;
  except
    on E: Exception do
    begin
      Inc(Failures);
      Writeln('  FAIL TFormPas -> ', E.ClassName, ': ', E.Message);
    end;
  end;

  try
    FormCashier := TMainForm.Create(nil);
    try
      Writeln(Format('  ok   TMainForm  (поле кода=%s, поле баллов=%s)',
        [FormCashier.edt_result.Name, FormCashier.SpinEdit1.Name]));
    finally
      FormCashier.Free;
    end;
  except
    on E: Exception do
    begin
      Inc(Failures);
      Writeln('  FAIL TMainForm -> ', E.ClassName, ': ', E.Message);
    end;
  end;

  Writeln;
  if Failures = 0 then
    Writeln('ИТОГ: обе формы загружаются')
  else
    Writeln('ИТОГ: провалено проверок: ', Failures);
  ExitCode := Failures;
end.
