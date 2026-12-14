import { useState } from 'react'
import './App.css'

const roleNames = {
  ROLE_ADMINISTRATOR: 'Администратор',
  ROLE_OPERATOR: 'Оператор',
  ROLE_GUEST: 'Гость',
  administrator: 'Администратор',
  operator: 'Оператор',
  guest: 'Гость',
}

const columnNames = {
  id: 'ID', username: 'Логин', full_name: 'ФИО', role: 'Роль',
  is_active: 'Активен', created_at: 'Создан', order_number: 'Заказ',
  client_name: 'Клиент', price_rub: 'Стоимость, ₽', paid_rub: 'Оплачено, ₽',
  balance_due_rub: 'Остаток, ₽', status_code: 'Код статуса', status_name: 'Статус',
  origin_city: 'Откуда', destination_city: 'Куда', route_name: 'Маршрут',
  driver_name: 'Водитель', truck_number: 'Тягач', trailer_number: 'Полуприцеп',
  planned_start: 'Начало', planned_end: 'Окончание', actual_departure: 'Отправление',
  actual_arrival: 'Прибытие', distance_km: 'Расстояние, км', mass_kg: 'Масса, кг',
  volume_m3: 'Объём, м³', delivery_due: 'Срок доставки', contract_rub: 'Договор, ₽',
  expense_rub: 'Расходы, ₽', cash_result_rub: 'Финансовый результат, ₽',
  report_date: 'Дата', received_rub: 'Поступления, ₽', spent_rub: 'Расходы, ₽',
  completed_shipments: 'Завершено перевозок', total_km: 'Пробег, км',
  resource_type: 'Тип ресурса', registration_number: 'Регистрационный номер',
  condition: 'Состояние', active_bookings: 'Активные назначения', in_transit: 'В пути',
  name: 'Наименование', order_count: 'Количество заказов', total_contract_rub: 'Сумма договоров, ₽',
  delivery_result: 'Результат доставки',
}

const reportOptions = [
  ['fleet-load', 'Загрузка автопарка'],
  ['drivers', 'Отчёт по водителям'],
  ['order-finance', 'Финансы по заказам'],
  ['daily-finance', 'Финансы по дням'],
  ['clients', 'Отчёт по клиентам'],
  ['deliveries', 'Соблюдение сроков доставки'],
]

const statusNames = {
  planned: 'Запланирована', ready: 'Готова к отправлению',
  in_transit: 'В пути', delivered: 'Доставлена',
  completed: 'Завершена', cancelled: 'Отменена', new: 'Новый заказ',
}

const nextStatuses = {
  planned: ['ready', 'cancelled'],
  ready: ['planned', 'in_transit', 'cancelled'],
  in_transit: ['delivered'],
  delivered: ['completed'],
  completed: [],
  cancelled: [],
}

function formatCell(key, value) {
  if (value === null || value === undefined || value === '') return '—'
  if (typeof value === 'boolean') return value ? 'Да' : 'Нет'
  if (key === 'role' || key === 'status_code') return roleNames[value] || statusNames[value] || value
  if (key === 'delivery_result') {
    return ({ on_time: 'В срок', late: 'С опозданием', overdue: 'Просрочена', pending: 'Ожидает', cancelled: 'Отменена' })[value] || value
  }
  if (typeof value === 'string' && /(_at|_start|_end|arrival|departure|due|report_date)$/.test(key)) {
    const date = new Date(value)
    if (!Number.isNaN(date.getTime())) return date.toLocaleString('ru-RU')
  }
  if (typeof value === 'number' && /rub$|_rub$/.test(key)) {
    return new Intl.NumberFormat('ru-RU', { maximumFractionDigits: 2 }).format(value)
  }
  return String(value)
}

function DataTable({ rows, onStatusChange, readOnly = false }) {
  if (!rows.length) return <div className="empty-state">Записей пока нет.</div>
  const keys = Object.keys(rows[0])

  return (
    <div className="table-wrap">
      <table className="data-table">
        <thead>
          <tr>
            {keys.map(key => <th key={key}>{columnNames[key] || key}</th>)}
            {onStatusChange && !readOnly && <th>Действия</th>}
          </tr>
        </thead>
        <tbody>
          {rows.map((row, index) => (
            <tr key={row.id ?? row.order_id ?? index}>
              {keys.map(key => <td key={key}>{formatCell(key, row[key])}</td>)}
              {onStatusChange && !readOnly && (
                <td>
                  <div className="row-actions">
                    {(nextStatuses[row.status_code] || []).map(status => (
                      <button key={status} className="mini-button" onClick={() => onStatusChange(row.id, status)}>
                        {statusNames[status]}
                      </button>
                    ))}
                  </div>
                </td>
              )}
            </tr>
          ))}
        </tbody>
      </table>
    </div>
  )
}

function App() {
  const [username, setUsername] = useState('')
  const [password, setPassword] = useState('')
  const [user, setUser] = useState(null)
  const [authHeader, setAuthHeader] = useState('')
  const [error, setError] = useState('')
  const [loading, setLoading] = useState(false)
  const [activeTab, setActiveTab] = useState('')
  const [records, setRecords] = useState([])
  const [dataTitle, setDataTitle] = useState('')
  const [dataLoading, setDataLoading] = useState(false)
  const [dataError, setDataError] = useState('')
  const [references, setReferences] = useState(null)
  const [notice, setNotice] = useState('')
  const [mutationLoading, setMutationLoading] = useState(false)
  const [showOrderForm, setShowOrderForm] = useState(false)
  const [showShipmentForm, setShowShipmentForm] = useState(false)
  const [selectedReport, setSelectedReport] = useState('fleet-load')
  const [orderForm, setOrderForm] = useState({
    orderNumber: '', clientId: '', priceRub: '', pickupFrom: '', deliveryDue: '', notes: '',
    cargoCategoryId: '', cargoName: '', massKg: '', volumeM3: '', lengthM: '', widthM: '', heightM: '', specialConditions: '',
  })
  const [shipmentForm, setShipmentForm] = useState({
    orderId: '', routeId: '', driverId: '', truckId: '', trailerId: '', plannedStart: '', plannedEnd: '',
  })

  async function api(path, authorization = authHeader, options = {}) {
    const headers = { ...(options.headers || {}) }
    if (authorization) headers.Authorization = authorization
    if (options.body) headers['Content-Type'] = 'application/json'
    const response = await fetch(path, { ...options, headers })
    const text = await response.text()
    let body = null
    try { body = text ? JSON.parse(text) : null } catch { body = text }
    if (!response.ok) {
      if (response.status === 401) throw new Error('Сессия истекла или неверные учётные данные.')
      throw new Error(body?.message || `Ошибка сервера: ${response.status}`)
    }
    return body
  }

  async function loadTab(tab, authorization = authHeader, roles = user?.roles || [], reportKey = selectedReport) {
    const guest = roles.includes('ROLE_GUEST') && !roles.includes('ROLE_ADMINISTRATOR') && !roles.includes('ROLE_OPERATOR')
    const pages = {
      users: ['/api/admin/users', 'Пользователи системы'],
      orders: ['/api/orders', 'Заказы'],
      shipments: [guest ? '/api/guest/shipments' : '/api/shipments', 'Перевозки'],
      reports: [`/api/reports/${reportKey}`, reportOptions.find(item => item[0] === reportKey)?.[1] || 'Отчёты'],
    }
    const page = pages[tab]
    if (!page) return
    setActiveTab(tab)
    setDataTitle(page[1])
    setDataLoading(true)
    setDataError('')
    setNotice('')
    try {
      const data = await api(page[0], authorization)
      setRecords(Array.isArray(data) ? data : [])
    } catch (err) {
      setRecords([])
      setDataError(err.message)
    } finally {
      setDataLoading(false)
    }
  }

  async function loadReferences(authorization) {
    try {
      const data = await api('/api/reference-data', authorization)
      setReferences(data)
    } catch (err) {
      setReferences(null)
      setDataError(err.message)
    }
  }

  async function handleSubmit(event) {
    event.preventDefault()
    setError('')
    setLoading(true)
    try {
      const token = `Basic ${btoa(`${username.trim()}:${password}`)}`
      const profile = await api('/api/auth/me', token)
      setUser(profile)
      setAuthHeader(token)
      setPassword('')
      const initialTab = profile.roles.includes('ROLE_ADMINISTRATOR') ? 'users'
        : profile.roles.includes('ROLE_OPERATOR') ? 'orders' : 'shipments'
      await loadTab(initialTab, token, profile.roles)
      if (!profile.roles.includes('ROLE_GUEST') || profile.roles.length > 1) await loadReferences(token)
    } catch (err) {
      setError(err.message)
    } finally {
      setLoading(false)
    }
  }

  function logout() {
    setUser(null)
    setUsername('')
    setPassword('')
    setAuthHeader('')
    setRecords([])
    setReferences(null)
    setError('')
    setDataError('')
    setNotice('')
    setActiveTab('')
  }

  function tabsForUser() {
    if (user.roles.includes('ROLE_ADMINISTRATOR')) return [
      ['users', 'Пользователи'], ['orders', 'Заказы'], ['shipments', 'Перевозки'], ['reports', 'Отчёты'],
    ]
    if (user.roles.includes('ROLE_OPERATOR')) return [
      ['orders', 'Заказы'], ['shipments', 'Перевозки'], ['reports', 'Отчёты'],
    ]
    return [['shipments', 'Перевозки']]
  }

  async function submitOrder(event) {
    event.preventDefault()
    setMutationLoading(true)
    setDataError('')
    setNotice('')
    try {
      const payload = {
        ...orderForm,
        clientId: Number(orderForm.clientId),
        priceRub: Number(orderForm.priceRub),
        pickupFrom: new Date(orderForm.pickupFrom).toISOString(),
        deliveryDue: new Date(orderForm.deliveryDue).toISOString(),
        cargoCategoryId: Number(orderForm.cargoCategoryId),
        massKg: Number(orderForm.massKg),
        volumeM3: Number(orderForm.volumeM3),
        lengthM: orderForm.lengthM ? Number(orderForm.lengthM) : null,
        widthM: orderForm.widthM ? Number(orderForm.widthM) : null,
        heightM: orderForm.heightM ? Number(orderForm.heightM) : null,
      }
      const result = await api('/api/orders', authHeader, { method: 'POST', body: JSON.stringify(payload) })
      setShowOrderForm(false)
      setOrderForm({ orderNumber: '', clientId: '', priceRub: '', pickupFrom: '', deliveryDue: '', notes: '', cargoCategoryId: '', cargoName: '', massKg: '', volumeM3: '', lengthM: '', widthM: '', heightM: '', specialConditions: '' })
      await loadTab('orders')
      await loadReferences(authHeader)
      setNotice(`${result.message} ID: ${result.id}`)
    } catch (err) {
      setDataError(err.message)
    } finally {
      setMutationLoading(false)
    }
  }

  async function submitShipment(event) {
    event.preventDefault()
    setMutationLoading(true)
    setDataError('')
    setNotice('')
    try {
      const payload = {
        orderId: Number(shipmentForm.orderId), routeId: Number(shipmentForm.routeId),
        driverId: Number(shipmentForm.driverId), truckId: Number(shipmentForm.truckId),
        trailerId: Number(shipmentForm.trailerId),
        plannedStart: new Date(shipmentForm.plannedStart).toISOString(),
        plannedEnd: new Date(shipmentForm.plannedEnd).toISOString(),
      }
      const result = await api('/api/shipments', authHeader, { method: 'POST', body: JSON.stringify(payload) })
      setShowShipmentForm(false)
      setShipmentForm({ orderId: '', routeId: '', driverId: '', truckId: '', trailerId: '', plannedStart: '', plannedEnd: '' })
      await loadTab('shipments')
      await loadReferences(authHeader)
      setNotice(result.message)
    } catch (err) {
      setDataError(err.message)
    } finally {
      setMutationLoading(false)
    }
  }

  async function updateStatus(id, status) {
    setDataError('')
    setNotice('')
    try {
      const result = await api(`/api/shipments/${id}/status`, authHeader, {
        method: 'PUT', body: JSON.stringify({ status }),
      })
      await loadTab('shipments')
      setNotice(result.message)
    } catch (err) {
      setDataError(err.message)
    }
  }

  const isGuest = user?.roles?.includes('ROLE_GUEST') && !user?.roles?.includes('ROLE_ADMINISTRATOR') && !user?.roles?.includes('ROLE_OPERATOR')

  return (
    <main className={`app-shell ${user ? 'app-shell-dashboard' : ''}`}>
      <section className="intro-panel">
        <div className="brand">
          <div className="brand-symbol">S</div>
          <div>
            <div className="brand-name">SCRAP</div>
            <div className="brand-caption">LOGISTICS MANAGEMENT</div>
          </div>
        </div>

        <div className="intro-content">
          <div className="eyebrow">СИСТЕМА УПРАВЛЕНИЯ ПЕРЕВОЗКАМИ</div>
          <h1>Логистика<br />под полным<br /><span>контролем.</span></h1>
          <p className="intro-description">Управляйте заказами, перевозками и поставками в едином информационном пространстве.</p>
          <div className="features">
            <div className="feature"><span>01</span>Управление заказами</div>
            <div className="feature"><span>02</span>Контроль перевозок</div>
            <div className="feature"><span>03</span>Управление доступом</div>
          </div>
        </div>

        <div className="intro-footer"><span>SCRAP · Внутренняя система</span><span>VERSION 1.0</span></div>
      </section>

      <section className="auth-panel">
        <div className="auth-card">
          <div className="mobile-brand">SCRAP</div>
          {user ? (
            <div className="dashboard-panel">
              <div className="dashboard-header">
                <div>
                  <div className="auth-eyebrow">ПАНЕЛЬ УПРАВЛЕНИЯ</div>
                  <h2>Добро пожаловать, {user.username}!</h2>
                  <p className="auth-description">{user.roles.map(role => roleNames[role] || role).join(', ')}</p>
                </div>
                <button className="logout-button" onClick={logout}>Выйти</button>
              </div>

              <nav className="dashboard-tabs">
                {tabsForUser().map(([tab, label]) => (
                  <button key={tab} className={activeTab === tab ? 'tab-button active' : 'tab-button'} onClick={() => loadTab(tab)}>{label}</button>
                ))}
              </nav>

              {notice && <div className="success-message">{notice}</div>}
              {dataError && <div className="error-message dashboard-error" role="alert">{dataError}</div>}

              <div className="data-section">
                <div className="data-heading">
                  <h3>{dataTitle}</h3>
                  {activeTab === 'orders' && !isGuest && <button className="primary-small" onClick={() => setShowOrderForm(value => !value)}>{showOrderForm ? 'Скрыть форму' : '+ Создать заказ'}</button>}
                  {activeTab === 'shipments' && !isGuest && <button className="primary-small" onClick={() => setShowShipmentForm(value => !value)}>{showShipmentForm ? 'Скрыть форму' : '+ Назначить перевозку'}</button>}
                  {activeTab === 'reports' && <select className="report-select" value={selectedReport} onChange={event => { const value = event.target.value; setSelectedReport(value); loadTab('reports', authHeader, user.roles, value) }}>{reportOptions.map(([value, label]) => <option key={value} value={value}>{label}</option>)}</select>}
                </div>

                {showOrderForm && activeTab === 'orders' && (
                  <form className="editor-form" onSubmit={submitOrder}>
                    <h4>Новый заказ и грузовая позиция</h4>
                    <div className="form-grid">
                      <label>Номер заказа<input required value={orderForm.orderNumber} onChange={e => setOrderForm({ ...orderForm, orderNumber: e.target.value })} placeholder="SCRAP-0003" /></label>
                      <label>Клиент<select required value={orderForm.clientId} onChange={e => setOrderForm({ ...orderForm, clientId: e.target.value })}><option value="">Выберите клиента</option>{references?.clients?.map(item => <option key={item.id} value={item.id}>{item.name}</option>)}</select></label>
                      <label>Стоимость, ₽<input required type="number" min="0" step="0.01" value={orderForm.priceRub} onChange={e => setOrderForm({ ...orderForm, priceRub: e.target.value })} /></label>
                      <label>Забрать с<input required type="datetime-local" value={orderForm.pickupFrom} onChange={e => setOrderForm({ ...orderForm, pickupFrom: e.target.value })} /></label>
                      <label>Доставить до<input required type="datetime-local" value={orderForm.deliveryDue} onChange={e => setOrderForm({ ...orderForm, deliveryDue: e.target.value })} /></label>
                      <label>Категория груза<select required value={orderForm.cargoCategoryId} onChange={e => setOrderForm({ ...orderForm, cargoCategoryId: e.target.value })}><option value="">Выберите категорию</option>{references?.cargoCategories?.map(item => <option key={item.id} value={item.id}>{item.name}</option>)}</select></label>
                      <label>Наименование груза<input required value={orderForm.cargoName} onChange={e => setOrderForm({ ...orderForm, cargoName: e.target.value })} /></label>
                      <label>Масса, кг<input required type="number" min="0.01" step="0.01" value={orderForm.massKg} onChange={e => setOrderForm({ ...orderForm, massKg: e.target.value })} /></label>
                      <label>Объём, м³<input required type="number" min="0.001" step="0.001" value={orderForm.volumeM3} onChange={e => setOrderForm({ ...orderForm, volumeM3: e.target.value })} /></label>
                      <label>Длина, м<input type="number" min="0.001" step="0.001" value={orderForm.lengthM} onChange={e => setOrderForm({ ...orderForm, lengthM: e.target.value })} /></label>
                      <label>Ширина, м<input type="number" min="0.001" step="0.001" value={orderForm.widthM} onChange={e => setOrderForm({ ...orderForm, widthM: e.target.value })} /></label>
                      <label>Высота, м<input type="number" min="0.001" step="0.001" value={orderForm.heightM} onChange={e => setOrderForm({ ...orderForm, heightM: e.target.value })} /></label>
                      <label className="wide-field">Примечания к заказу<input value={orderForm.notes} onChange={e => setOrderForm({ ...orderForm, notes: e.target.value })} /></label>
                    </div>
                    <button className="primary-small" type="submit" disabled={mutationLoading}>{mutationLoading ? 'Сохранение...' : 'Сохранить заказ'}</button>
                  </form>
                )}

                {showShipmentForm && activeTab === 'shipments' && (
                  <form className="editor-form" onSubmit={submitShipment}>
                    <h4>Назначение перевозки</h4>
                    <div className="form-grid">
                      <label>Заказ<select required value={shipmentForm.orderId} onChange={e => setShipmentForm({ ...shipmentForm, orderId: e.target.value })}><option value="">Выберите заказ</option>{references?.unassignedOrders?.map(item => <option key={item.id} value={item.id}>{item.name}</option>)}</select></label>
                      <label>Маршрут<select required value={shipmentForm.routeId} onChange={e => setShipmentForm({ ...shipmentForm, routeId: e.target.value })}><option value="">Выберите маршрут</option>{references?.routes?.map(item => <option key={item.id} value={item.id}>{item.label}</option>)}</select></label>
                      <label>Водитель<select required value={shipmentForm.driverId} onChange={e => setShipmentForm({ ...shipmentForm, driverId: e.target.value })}><option value="">Выберите водителя</option>{references?.drivers?.map(item => <option key={item.id} value={item.id}>{item.name}</option>)}</select></label>
                      <label>Тягач<select required value={shipmentForm.truckId} onChange={e => setShipmentForm({ ...shipmentForm, truckId: e.target.value })}><option value="">Выберите тягач</option>{references?.trucks?.map(item => <option key={item.id} value={item.id}>{item.name}</option>)}</select></label>
                      <label>Полуприцеп<select required value={shipmentForm.trailerId} onChange={e => setShipmentForm({ ...shipmentForm, trailerId: e.target.value })}><option value="">Выберите полуприцеп</option>{references?.trailers?.map(item => <option key={item.id} value={item.id}>{item.name}</option>)}</select></label>
                      <label>Начало<input required type="datetime-local" value={shipmentForm.plannedStart} onChange={e => setShipmentForm({ ...shipmentForm, plannedStart: e.target.value })} /></label>
                      <label>Окончание<input required type="datetime-local" value={shipmentForm.plannedEnd} onChange={e => setShipmentForm({ ...shipmentForm, plannedEnd: e.target.value })} /></label>
                    </div>
                    <p className="form-hint">База данных дополнительно проверит сроки заказа, грузоподъёмность, удостоверение водителя и пересечение бронирований.</p>
                    <button className="primary-small" type="submit" disabled={mutationLoading}>{mutationLoading ? 'Назначение...' : 'Назначить перевозку'}</button>
                  </form>
                )}

                {dataLoading ? <div className="empty-state">Загрузка данных...</div> : (
                  <DataTable rows={records} onStatusChange={activeTab === 'shipments' && !isGuest ? updateStatus : null} readOnly={isGuest} />
                )}
              </div>
            </div>
          ) : (
            <>
              <div className="auth-eyebrow">ДОБРО ПОЖАЛОВАТЬ</div>
              <h2>Вход в систему</h2>
              <p className="auth-description">Введите свои учётные данные для продолжения.</p>
              <form onSubmit={handleSubmit}>
                <label htmlFor="username">Логин</label>
                <input id="username" type="text" placeholder="Введите логин" value={username} onChange={event => setUsername(event.target.value)} autoComplete="username" required />
                <label htmlFor="password">Пароль</label>
                <input id="password" type="password" placeholder="Введите пароль" value={password} onChange={event => setPassword(event.target.value)} autoComplete="current-password" required />
                {error && <div className="error-message" role="alert">{error}</div>}
                <button className="submit-button" type="submit" disabled={loading}>{loading ? 'Проверка...' : 'Войти в систему'}{!loading && <span>→</span>}</button>
              </form>
            </>
          )}
          <div className="auth-footer"><span>Защищённое соединение</span><span>SCRAP © 2026</span></div>
        </div>
      </section>
    </main>
  )
}

export default App
