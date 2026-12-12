-- Verificación de J (agenda). Esperado: rls=true, 4 políticas, anon sin permisos, 317 contactos tras la carga.
SELECT relrowsecurity AS rls FROM pg_class WHERE oid = 'public.agenda_contactos'::regclass;
SELECT policyname, cmd FROM pg_policies WHERE tablename = 'agenda_contactos' ORDER BY cmd;
SELECT has_table_privilege('anon', 'public.agenda_contactos', 'SELECT') AS anon_puede_leer;  -- false
SELECT count(*) AS contactos FROM public.agenda_contactos;                                    -- 317
