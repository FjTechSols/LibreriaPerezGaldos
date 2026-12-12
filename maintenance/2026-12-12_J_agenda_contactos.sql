-- =====================================================================================
-- J · Agenda de contactos (módulo "Agenda" del panel de administración)
--
-- Tabla agenda_contactos: lista interna de teléfonos y correos de la librería
-- (proveedores, instituciones, conocidos...). No es la tabla de clientes.
-- Acceso solo para el personal, nunca anon ni clientes (rol 'usuario'):
--   · leer:      super_admin, admin, editor, visualizador
--   · crear/editar: super_admin, admin, editor
--   · borrar:    super_admin, admin
-- Los datos iniciales (CSV) se cargan aparte: datos_privados/2026-12-12_J_agenda_datos.sql
-- =====================================================================================
BEGIN;

CREATE TABLE IF NOT EXISTS public.agenda_contactos (
  id          bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  nombre      text NOT NULL CHECK (length(btrim(nombre)) > 0),
  telefono    text,
  telefono2   text,
  email       text,
  notas       text,
  created_at  timestamptz NOT NULL DEFAULT now(),
  updated_at  timestamptz NOT NULL DEFAULT now(),
  created_by  uuid DEFAULT auth.uid()
);

CREATE INDEX IF NOT EXISTS agenda_contactos_nombre_idx ON public.agenda_contactos (lower(nombre));

CREATE OR REPLACE FUNCTION public.agenda_contactos_set_updated_at()
RETURNS trigger LANGUAGE plpgsql SET search_path TO 'public', 'pg_temp' AS $$
BEGIN
  NEW.updated_at := now();
  RETURN NEW;
END $$;

DROP TRIGGER IF EXISTS agenda_contactos_updated_at ON public.agenda_contactos;
CREATE TRIGGER agenda_contactos_updated_at
  BEFORE UPDATE ON public.agenda_contactos
  FOR EACH ROW EXECUTE FUNCTION public.agenda_contactos_set_updated_at();

ALTER TABLE public.agenda_contactos ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON public.agenda_contactos FROM PUBLIC, anon;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.agenda_contactos TO authenticated;
GRANT ALL ON public.agenda_contactos TO service_role;

DROP POLICY IF EXISTS agenda_select ON public.agenda_contactos;
CREATE POLICY agenda_select ON public.agenda_contactos FOR SELECT TO authenticated
  USING (public.tiene_algun_rol(ARRAY['super_admin', 'admin', 'editor', 'visualizador']));

DROP POLICY IF EXISTS agenda_insert ON public.agenda_contactos;
CREATE POLICY agenda_insert ON public.agenda_contactos FOR INSERT TO authenticated
  WITH CHECK (public.tiene_algun_rol(ARRAY['super_admin', 'admin', 'editor']));

DROP POLICY IF EXISTS agenda_update ON public.agenda_contactos;
CREATE POLICY agenda_update ON public.agenda_contactos FOR UPDATE TO authenticated
  USING (public.tiene_algun_rol(ARRAY['super_admin', 'admin', 'editor']))
  WITH CHECK (public.tiene_algun_rol(ARRAY['super_admin', 'admin', 'editor']));

DROP POLICY IF EXISTS agenda_delete ON public.agenda_contactos;
CREATE POLICY agenda_delete ON public.agenda_contactos FOR DELETE TO authenticated
  USING (public.tiene_algun_rol(ARRAY['super_admin', 'admin']));

COMMIT;
