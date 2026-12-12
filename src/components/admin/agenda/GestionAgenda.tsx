import { useState, useEffect, useMemo, useCallback } from 'react';
import { BookUser, Plus, Edit2, Trash2, Search, X, Mail, Phone, StickyNote } from 'lucide-react';
import {
  AgendaContacto, AgendaFormData,
  getAgenda, crearContacto, actualizarContacto, eliminarContacto,
} from '../../../services/agendaService';
import '../../../styles/components/GestionClientes.css';
import { MessageModal } from '../../MessageModal';
import { Pagination } from '../../Pagination';

const emptyForm: AgendaFormData = { nombre: '', telefono: '', telefono2: '', email: '', notas: '' };

// Sin tildes ni mayúsculas, y teléfonos sin espacios, para que "927257041" encuentre "927 257041".
const norm = (s: string | null) => (s || '').normalize('NFD').replace(/[̀-ͯ]/g, '').toLowerCase();
const digits = (s: string | null) => (s || '').replace(/\D/g, '');

const telHref = (t: string) => `tel:${t.replace(/[^\d+]/g, '')}`;
// Las notas suelen traer enlaces: se muestran pulsables.
const linkify = (text: string) =>
  text.split(/(https?:\/\/\S+)/g).map((part, i) =>
    /^https?:\/\//.test(part)
      ? <a key={i} href={part} target="_blank" rel="noopener noreferrer">{part}</a>
      : part
  );

export function GestionAgenda() {
  const [contactos, setContactos] = useState<AgendaContacto[]>([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);
  const [search, setSearch] = useState('');
  const [page, setPage] = useState(1);
  const [pageSize, setPageSize] = useState(24);

  const [showModal, setShowModal] = useState(false);
  const [editing, setEditing] = useState<AgendaContacto | null>(null);
  const [form, setForm] = useState<AgendaFormData>(emptyForm);
  const [formError, setFormError] = useState<string | null>(null);
  const [saving, setSaving] = useState(false);

  const [toDelete, setToDelete] = useState<AgendaContacto | null>(null);

  const load = useCallback(async () => {
    try {
      setLoading(true);
      setContactos(await getAgenda());
      setError(null);
    } catch (e) {
      console.error('Error cargando la agenda:', e);
      setError('No se pudo cargar la agenda');
    } finally {
      setLoading(false);
    }
  }, []);

  useEffect(() => { load(); }, [load]);
  useEffect(() => { setPage(1); }, [search, pageSize]);

  const filtered = useMemo(() => {
    const q = norm(search.trim());
    if (!q) return contactos;
    // Solo si lo escrito parece un teléfono: "clave 0000" no debe coincidir con teléfonos que contengan 0000.
    const qd = /^[\d\s+().-]+$/.test(q) ? digits(q) : '';
    return contactos.filter(c =>
      norm(c.nombre).includes(q) || norm(c.email).includes(q) || norm(c.notas).includes(q) ||
      (qd.length >= 3 && (digits(c.telefono).includes(qd) || digits(c.telefono2).includes(qd))) ||
      norm(c.telefono).includes(q) || norm(c.telefono2).includes(q)
    );
  }, [contactos, search]);

  const pageItems = filtered.slice((page - 1) * pageSize, page * pageSize);

  const openModal = (c?: AgendaContacto) => {
    setEditing(c || null);
    setForm(c ? {
      nombre: c.nombre, telefono: c.telefono || '', telefono2: c.telefono2 || '',
      email: c.email || '', notas: c.notas || '',
    } : emptyForm);
    setFormError(null);
    setShowModal(true);
  };

  const closeModal = () => { setShowModal(false); setEditing(null); setFormError(null); };

  const handleSave = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!form.nombre.trim()) { setFormError('El nombre es obligatorio'); return; }
    if (form.email.trim() && !/^\S+@\S+\.\S+$/.test(form.email.trim())) {
      setFormError('El email no es válido'); return;
    }
    try {
      setSaving(true);
      const saved = editing ? await actualizarContacto(editing.id, form) : await crearContacto(form);
      setContactos(prev => {
        const next = editing ? prev.map(c => (c.id === saved.id ? saved : c)) : [...prev, saved];
        return next.sort((a, b) => a.nombre.localeCompare(b.nombre, 'es', { sensitivity: 'base' }));
      });
      closeModal();
    } catch (err) {
      console.error('Error guardando contacto:', err);
      setFormError('No se pudo guardar. Comprueba tus permisos e inténtalo de nuevo.');
    } finally {
      setSaving(false);
    }
  };

  const confirmDelete = async () => {
    if (!toDelete) return;
    const c = toDelete;
    setToDelete(null);
    try {
      await eliminarContacto(c.id);
      setContactos(prev => prev.filter(x => x.id !== c.id));
    } catch (err) {
      console.error('Error borrando contacto:', err);
      setError(err instanceof Error ? err.message : 'No se pudo borrar el contacto');
    }
  };

  const set = (k: keyof AgendaFormData) => (e: React.ChangeEvent<HTMLInputElement | HTMLTextAreaElement>) =>
    setForm(f => ({ ...f, [k]: e.target.value }));

  return (
    <div className="gestion-clientes">
      <div className="clientes-header">
        <div className="header-top">
          <h2><BookUser size={24} /> Agenda de contactos</h2>
          <button onClick={() => openModal()} className="cliente-btn-primary">
            <Plus size={20} /> Nuevo contacto
          </button>
        </div>
        <div className="filters-search-container">
          <div className="cliente-search-bar" style={{ marginTop: 0 }}>
            <Search size={20} />
            <input
              type="text"
              placeholder="Buscar por nombre, teléfono, email o notas..."
              value={search}
              onChange={e => setSearch(e.target.value)}
            />
            {search && (
              <button onClick={() => setSearch('')} className="cliente-clear-search" aria-label="Limpiar búsqueda">
                <X size={16} />
              </button>
            )}
          </div>
          <span className="text-secondary" style={{ fontSize: '0.85rem' }}>
            {filtered.length} de {contactos.length} contactos
          </span>
        </div>
      </div>

      {error && (
        <div className="error-message">
          {error}
          <button onClick={() => setError(null)}><X size={16} /></button>
        </div>
      )}

      {loading ? (
        <div className="empty-state"><p>Cargando agenda...</p></div>
      ) : pageItems.length === 0 ? (
        <div className="empty-state">
          <BookUser size={48} />
          <p>{search ? 'Ningún contacto coincide con la búsqueda' : 'La agenda está vacía'}</p>
        </div>
      ) : (
        <div className="clientes-grid">
          {pageItems.map(c => (
            <div key={c.id} className="cliente-card">
              <div className="cliente-header">
                <h3>{c.nombre}</h3>
                <div className="cliente-actions">
                  <button onClick={() => openModal(c)} className="cliente-btn-icon" title="Editar" aria-label={`Editar ${c.nombre}`}>
                    <Edit2 size={16} />
                  </button>
                  <button onClick={() => setToDelete(c)} className="cliente-btn-icon danger" title="Eliminar" aria-label={`Eliminar ${c.nombre}`}>
                    <Trash2 size={16} />
                  </button>
                </div>
              </div>
              <div className="cliente-info">
                {[c.telefono, c.telefono2].filter((t): t is string => !!t).map(t => (
                  <div className="info-row" key={t}>
                    <Phone size={16} />
                    <a href={telHref(t)}>{t}</a>
                  </div>
                ))}
                {c.email && (
                  <div className="info-row">
                    <Mail size={16} />
                    <a href={`mailto:${c.email}`}>{c.email}</a>
                  </div>
                )}
                {c.notas && (
                  <div className="info-row" style={{ alignItems: 'flex-start', overflowWrap: 'anywhere' }}>
                    <StickyNote size={16} style={{ flexShrink: 0, marginTop: 2 }} />
                    <span>{linkify(c.notas)}</span>
                  </div>
                )}
              </div>
            </div>
          ))}
        </div>
      )}

      <Pagination
        currentPage={page}
        totalPages={Math.max(1, Math.ceil(filtered.length / pageSize))}
        itemsPerPage={pageSize}
        totalItems={filtered.length}
        onPageChange={p => { setPage(p); window.scrollTo({ top: 0, behavior: 'smooth' }); }}
        onItemsPerPageChange={setPageSize}
        showItemsPerPageSelector={true}
        itemsPerPageOptions={[12, 24, 48, 96]}
      />

      {showModal && (
        <div className="cliente-modal-overlay" onClick={closeModal}>
          <div className="cliente-modal-content" onClick={e => e.stopPropagation()}>
            <div className="modal-header">
              <h3>{editing ? 'Editar contacto' : 'Nuevo contacto'}</h3>
              <button className="close-btn" onClick={closeModal} aria-label="Cerrar"><X size={20} /></button>
            </div>
            <form onSubmit={handleSave} className="cliente-form">
              {formError && <div className="form-error">{formError}</div>}
              <div className="form-group">
                <label htmlFor="ag-nombre">Nombre *</label>
                <input id="ag-nombre" value={form.nombre} onChange={set('nombre')} autoFocus required />
              </div>
              <div className="form-row">
                <div className="form-group">
                  <label htmlFor="ag-tel">Teléfono</label>
                  <input id="ag-tel" type="tel" value={form.telefono} onChange={set('telefono')} />
                </div>
                <div className="form-group">
                  <label htmlFor="ag-tel2">Teléfono 2</label>
                  <input id="ag-tel2" type="tel" value={form.telefono2} onChange={set('telefono2')} />
                </div>
              </div>
              <div className="form-group">
                <label htmlFor="ag-email">Email</label>
                <input id="ag-email" type="email" value={form.email} onChange={set('email')} />
              </div>
              <div className="form-group">
                <label htmlFor="ag-notas">Notas</label>
                <textarea id="ag-notas" rows={4} value={form.notas} onChange={set('notas')} />
              </div>
              <div className="form-actions">
                <button type="button" onClick={closeModal} className="cliente-btn-secondary">Cancelar</button>
                <button type="submit" className="cliente-btn-primary" disabled={saving}>
                  {saving ? 'Guardando...' : editing ? 'Guardar cambios' : 'Crear contacto'}
                </button>
              </div>
            </form>
          </div>
        </div>
      )}

      <MessageModal
        isOpen={!!toDelete}
        onClose={() => setToDelete(null)}
        title="Eliminar contacto"
        message={toDelete ? `¿Seguro que quieres eliminar a "${toDelete.nombre}"? Esta acción no se puede deshacer.` : ''}
        type="warning"
        buttonText="Eliminar"
        showCancel
        onConfirm={confirmDelete}
      />
    </div>
  );
}
