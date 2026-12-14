# SCRAP — система управления логистикой

Учебный проект, ПМ.11, вариант 2. Состав: PostgreSQL, Spring Boot REST API, React/Vite.

## Что реализовано

- PostgreSQL: схема `scrap`, 20 таблиц, ограничения, индексы, триггеры аудита и проверки логистических операций.
- SQL-процедуры: создание заказа, назначение перевозки, изменение статуса, завершение и отмена.
- SQL-представления: заказы, перевозки, загрузка автопарка, отчёты по водителям, финансам, клиентам и срокам доставки.
- Spring Security: HTTP Basic, BCrypt, роли администратора, оператора и гостя.
- REST API: авторизация, пользователи, заказы, назначение перевозок, изменение статусов, справочники и отчёты.
- React: вход, ролевые разделы, таблицы, форма создания заказа с грузом, форма назначения перевозки, изменение статусов и просмотр отчётов.

## Запуск

### 1. PostgreSQL

Требуется PostgreSQL 15+. Создать базу `scrap` и выполнить SQL-скрипты по инструкции `SCRAP_SQL/README.md`. Для демонстрационного наполнения использовать `SCRAP_SQL/install_with_demo.sql` на пустой базе.

SQL-группы `scrap_administrator`, `scrap_operator`, `scrap_guest`, `scrap_auth` создаются скриптом `04_roles.sql`. Отдельно нужны LOGIN-аккаунты, которые наследуют эти группы. Имена аккаунтов должны соответствовать настройкам ниже:

- `scrap_backend_guest` — член `scrap_guest`;
- `scrap_backend_auth` — член `scrap_auth`;
- `scrap_backend_operator` — член `scrap_operator`;
- `scrap_backend_admin` — член `scrap_administrator`.

Если эти аккаунты уже созданы и проверены, повторно создавать их не нужно.

### 2. Переменные окружения backend

В Windows CMD перед запуском Spring Boot задать пароли LOGIN-аккаунтов PostgreSQL:

```bat
set SCRAP_DB_PASSWORD=пароль_scrap_backend_guest
set SCRAP_AUTH_DB_PASSWORD=пароль_scrap_backend_auth
set SCRAP_OPERATOR_DB_PASSWORD=пароль_scrap_backend_operator
set SCRAP_ADMIN_DB_PASSWORD=пароль_scrap_backend_admin
```

Запуск из каталога `backend`:

```bat
mvnw.cmd spring-boot:run
```

Backend слушает `http://localhost:8080`.

### 3. Frontend

Во втором терминале:

```bat
cd scrap-frontend
npm install
npm run dev
```

Открыть адрес Vite, обычно `http://localhost:5173`. Vite проксирует `/api` на Spring Boot `http://localhost:8080`.

### 4. Демонстрационные пользователи приложения

Если выполнен `05_demo_data.sql`:

| Логин | Пароль | Роль |
|---|---|---|
| `admin` | `ScrapDemo!2026` | Администратор |
| `operator` | `ScrapDemo!2026` | Оператор |
| `guest` | `ScrapDemo!2026` | Гость |

Это учётные записи приложения в `scrap.users`. Они не являются LOGIN-аккаунтами PostgreSQL, которые использует backend.

## REST API

| Метод | URL | Доступ | Назначение |
|---|---|---|---|
| GET | `/api/auth/me` | Все роли | Текущий пользователь и роли |
| GET | `/api/admin/users` | Администратор | Список пользователей |
| GET | `/api/orders` | Администратор, оператор | Список заказов |
| POST | `/api/orders` | Администратор, оператор | Создать заказ и грузовую позицию |
| GET | `/api/shipments` | Администратор, оператор | Полный список перевозок |
| POST | `/api/shipments` | Администратор, оператор | Назначить перевозку |
| PUT | `/api/shipments/{id}/status` | Администратор, оператор | Изменить статус |
| GET | `/api/guest/shipments` | Все роли | Обезличенный список перевозок |
| GET | `/api/reference-data` | Администратор, оператор | Данные для форм |
| GET | `/api/reports/{report}` | Администратор, оператор | Отчётное представление |

Доступные ключи отчётов: `fleet-load`, `drivers`, `order-finance`, `daily-finance`, `clients`, `deliveries`.

## Важные замечания

- Backend не подключается к PostgreSQL под суперпользователем `postgres`: для проверки паролей и выполнения запросов используются отдельные LOGIN-аккаунты с ограниченными групповыми ролями.
- Основные бизнес-проверки назначения и статусов остаются в PostgreSQL: даты заказа, состояние транспорта, категория CE, грузоподъёмность, объём, габариты и пересечения бронирований.
- Учётные записи и пароли демонстрационные. Для реального использования их необходимо заменить.
