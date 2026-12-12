import { supabase } from '../lib/supabase';

export interface AgendaContacto {
  id: number;
  nombre: string;
  telefono: string | null;
  telefono2: string | null;
  email: string | null;
  notas: string | null;
  created_at: string;
  updated_at: string;
}

export interface AgendaFormData {
  nombre: string;
  telefono: string;
  telefono2: string;
  email: string;
  notas: string;
}

// Cadena vacía -> null, para no guardar textos en blanco.
const clean = (v: string) => (v.trim() === '' ? null : v.trim());

const toRow = (f: AgendaFormData) => ({
  nombre: f.nombre.trim(),
  telefono: clean(f.telefono),
  telefono2: clean(f.telefono2),
  email: clean(f.email),
  notas: clean(f.notas),
});

// La agenda es pequeña (cientos de filas): se carga entera y se filtra en el cliente.
// El rango explícito evita el tope de 1000 filas de PostgREST.
export const getAgenda = async (): Promise<AgendaContacto[]> => {
  const { data, error } = await supabase
    .from('agenda_contactos')
    .select('*')
    .order('nombre', { ascending: true })
    .range(0, 4999);
  if (error) throw error;
  return data || [];
};

export const crearContacto = async (f: AgendaFormData): Promise<AgendaContacto> => {
  const { data, error } = await supabase.from('agenda_contactos').insert(toRow(f)).select().single();
  if (error) throw error;
  return data;
};

export const actualizarContacto = async (id: number, f: AgendaFormData): Promise<AgendaContacto> => {
  const { data, error } = await supabase.from('agenda_contactos').update(toRow(f)).eq('id', id).select().single();
  if (error) throw error;
  return data;
};

export const eliminarContacto = async (id: number): Promise<void> => {
  // select() para detectar que RLS no dejó borrar nada (sin error, 0 filas).
  const { data, error } = await supabase.from('agenda_contactos').delete().eq('id', id).select('id');
  if (error) throw error;
  if (!data || data.length === 0) throw new Error('No tienes permiso para borrar este contacto');
};
