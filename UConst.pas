{ Общие константы и тип результата, который ожидает касса Paloma365. }
unit UConst;

interface

type
  /// <summary>Контракт с кассой: [0] — 'OK' либо 'Errors', [1] — сумма к оплате
  ///  либо текст ошибки. Менять нельзя: так его читает Paloma365.</summary>
  TMyResultStrings = array of WideString;

resourcestring
  sMyVersion = 'API UDS';
  sCompany = '.';

  sOK = 'OK';
  sError = 'Errors';

  sFirstRun = 'Требуется настройка плагина: укажите ID компании и API-ключ';
  sNoMoney = 'Не задана корректная сумма чека';
  sSaveOK = 'Настройки сохранены';

  sTestStart = 'Проверить связь';
  sTestGood = 'Связь установлена';
  sTestError = 'Ошибка связи';

  sCaptionScores = 'Баллы';
  sCaptionMaxDiscount = 'Максимум списания: ';
  sNotPurchaseCode = 'Этот код не предназначен для оплаты покупки';
  sNoCustomer = 'Клиент не найден';
  sCancelled = 'Операция отменена кассиром';

implementation

end.
