{ Только для теста: UFunc в initialization требует, чтобы плагин был загружен
  внутрь paloma_win.exe (проверка по мьютексу). Создаём мьютекс заранее,
  чтобы харнесс не упёрся в MessageBox. }
unit PreMutex;

interface

implementation

uses
  Winapi.Windows;

var
  H: THandle;

initialization
  H := CreateMutex(nil, False, 'paloma_win.exe');

finalization
  if H <> 0 then
    CloseHandle(H);

end.
