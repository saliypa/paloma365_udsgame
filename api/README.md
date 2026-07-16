# UDS Partner API — справочник для доработки

Материалы для дальнейшей работы с UDS: ссылки, модель авторизации, коллекция
запросов, подтверждённые на боевом API находки и тестовые данные.

## Креды (временно — в проекте)

- На период разработки реальные `companyId`/`apiKey` держим прямо в
  [uds-partner-v2.http](uds-partner-v2.http) для удобства — проект пока не опубликован.
- **Удалить перед первым коммитом / публикацией.** Секрет в системе контроля версий
  утекает навсегда; вдобавок этот `apiKey` засветился в переписке — на финальной стадии
  его стоит перевыпустить (Настройки → API).
- Штатное место хранения в рантайме — реестр `HKCU\Software\Paloma365\API UDSGame`
  (`CompanyId`, `ApiKeyEnc`), см. [Uds.Settings.pas](../Uds.Settings.pas).

## Ссылки

| Что | Где |
|---|---|
| Документация API | https://docs.uds.app/ |
| OpenAPI-спека (RU) | https://docs.uds.app/partner-v2.ru.yaml → вендорная копия: [partner-v2.ru.yaml](partner-v2.ru.yaml) |
| Базовый URL API | `https://api.uds.app/partner/v2` |
| Веб-кабинет | `https://admin.uds.app` (SPA, Angular) |
| SSO-вход кабинета | `https://login.uds.app` (Spring Security + ALTCHA PoW) |
| ALTCHA challenge | `https://api.uds.app/altcha/challenge/sso-prod` |

> Веб-кабинет headless-логином не автоматизируется: SSO + proof-of-work капча ALTCHA.
> Для данных используйте Partner API (ключ `companyId:apiKey`), а не кабинет.

## Авторизация и заголовки

- `Authorization: Basic base64(companyId + ":" + apiKey)`
- Обязательные: `Accept: application/json`, `Accept-Charset: utf-8`,
  `X-Origin-Request-Id` (UUID), `X-Timestamp` (ISO-8601 UTC). Для POST — `Content-Type: application/json`.

## Эндпоинты (что доступно ключом)

| Метод | Путь | Назначение |
|---|---|---|
| GET | `/settings` | настройки компании (тест связи) |
| GET | `/customers` | список клиентов |
| GET | `/customers/find` | поиск по `code` / `uid` / `phone` (только один параметр) |
| GET | `/operations` | список операций (новейшие сверху, `max<=50`, `offset`) |
| GET | `/operations/{id}` | одна операция |
| POST | `/operations/calc` | расчёт суммы к оплате при списании |
| POST | `/operations` | провести операцию (продажа/начисление/списание) |
| POST | `/operations/{id}/refund` | возврат (полный или `partialAmount`) |
| POST | `/operations/reward` | подарочные баллы клиенту |
| POST | `/operations/voucher` | ваучер |
| GET/POST | `/goods`, `/tags`, `/image-upload-url` | каталог, теги, загрузка картинок |

`POST /api/v2/events/*` в спеке — это **вебхуки** (UDS шлёт их на ваш адрес), не вызовы.

## Находки (проверено на боевом API)

1. **Списание баллов авторизуется только одноразовым `code`.** `calc`/операция по
   `uid` без кода → `maxPoints:0`, cash без скидки. По коду тот же клиент → списание
   доступно. `calc`/`find` код НЕ тратят — тратит только `POST /operations`. Плагин
   исправлен: `calc` теперь шлёт `code` (см. [Uds.Mapper.pas](../Uds.Mapper.pas)).
2. **`cash` считает сервер** — берите из ответа `find`/`calc`, не считайте вручную.
3. **Идемпотентность по `nonce`:** повтор запроса с тем же `nonce` возвращает ту же
   операцию, дубль не создаётся. Плагин: `nonce` стабилен на всю оплату клиента.
4. **Начисление** работает и по `uid` (без кода): `receipt.points=0` → кешбэк.
5. Возврат: `POST /operations/{id}/refund`, ответ — операция со `state:REVERSAL`,
   `origin.id` = исходная. Нужен `id` операции (кассе он сейчас не отдаётся — см. ниже).

## Тестовые данные (компания отладки)

- Компания: **Paloma365**, `companyId = 549756220679`, валюта **KZT**, промокод `vevg2214`.
- Настройки лояльности: базовый кешбэк 5%, макс. списание 50% чека, политика `CHARGE_SCORES`.
- Тестовый клиент: `uid = da15b1da-2da7-4610-b09b-88f71f0f2cd4`.
- Операции, созданные при отладке: `1452517740` (списание −50), `1452517973`
  (начисление), `1452528390` (списание −100), `1452552001` (начисление).

## Открытые вопросы по доработке

- **Возврат сквозь кассу невозможен без смены контракта:** касса не получает `id`
  операции (`Loyalty_IntMain` отдаёт только `[OK, cash]`), и нет экспорта для отмены.
  Нужен либо новый экспорт + возврат `id` кассе, либо отдельная утилита возврата.
- Суммы/шаг списания сейчас захардкожены в кассовом экране — кандидат в настройки.

## Файлы

- [partner-v2.ru.yaml](partner-v2.ru.yaml) — OpenAPI-спека Partner API v2.
- [uds-partner-v2.http](uds-partner-v2.http) — коллекция запросов (REST Client / JetBrains HTTP).
