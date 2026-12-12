-- =====================================================================================
-- H · Limpieza de avisos internos guardados en cuentas de clientes
--
-- Hasta el paso B, la web repartía los avisos internos para el personal («Nuevo Pedido»,
-- «Nueva Reserva», «Nueva Compra Solicitada») a todos los usuarios con rol_id 1 o 2, y
-- el rol 2 son todos los clientes. Cada cliente acumuló avisos de pedidos ajenos (nombres
-- de usuario y números de pedido de otras personas). Desde el paso B ya no se generan.
--
-- Se borran SOLO esos tres tipos de aviso y SOLO en cuentas de clientes (rol 'usuario'
-- sin ningún rol de personal activo). Los avisos propios del cliente («Pedido Realizado»,
-- «Reserva Confirmada», «Reserva Rechazada»…) y todos los del personal no se tocan.
--
-- Copia previa en respaldo.avisos_filtrados_20261021. El esquema 'respaldo' no está
-- expuesto en la API: ni la web ni la app pueden leerlo.
-- =====================================================================================
BEGIN;

CREATE SCHEMA IF NOT EXISTS respaldo;
REVOKE ALL ON SCHEMA respaldo FROM PUBLIC, anon, authenticated;

CREATE TABLE respaldo.avisos_filtrados_20261021 AS
SELECT n.*
FROM public.notificaciones n
JOIN public.usuarios u ON u.id = n.usuario_id
WHERE n.titulo IN ('Nuevo Pedido', 'Nueva Reserva', 'Nueva Compra Solicitada')
  AND u.rol_id = (SELECT id FROM public.roles WHERE nombre = 'usuario')
  AND NOT EXISTS (SELECT 1 FROM public.usuarios_roles ur WHERE ur.user_id = u.auth_user_id AND ur.activo);
REVOKE ALL ON respaldo.avisos_filtrados_20261021 FROM PUBLIC, anon, authenticated;

DO $$
DECLARE copiados int; borrados int; propios_antes int; propios_despues int; personal_antes int; personal_despues int;
BEGIN
  SELECT count(*) INTO copiados FROM respaldo.avisos_filtrados_20261021;
  -- Lo que NO se debe tocar, para comprobarlo después
  SELECT count(*) INTO propios_antes FROM public.notificaciones
   WHERE id NOT IN (SELECT id FROM respaldo.avisos_filtrados_20261021) AND usuario_id IN (SELECT id FROM public.usuarios WHERE rol_id = 2);
  SELECT count(*) INTO personal_antes FROM public.notificaciones
   WHERE usuario_id NOT IN (SELECT id FROM public.usuarios WHERE rol_id = 2)
      OR usuario_id IN (SELECT u.id FROM public.usuarios u JOIN public.usuarios_roles ur ON ur.user_id = u.auth_user_id AND ur.activo);

  DELETE FROM public.notificaciones WHERE id IN (SELECT id FROM respaldo.avisos_filtrados_20261021);
  GET DIAGNOSTICS borrados = ROW_COUNT;

  SELECT count(*) INTO propios_despues FROM public.notificaciones WHERE usuario_id IN (SELECT id FROM public.usuarios WHERE rol_id = 2)
    AND usuario_id NOT IN (SELECT u.id FROM public.usuarios u JOIN public.usuarios_roles ur ON ur.user_id = u.auth_user_id AND ur.activo);
  SELECT count(*) INTO personal_despues FROM public.notificaciones
   WHERE usuario_id NOT IN (SELECT id FROM public.usuarios WHERE rol_id = 2)
      OR usuario_id IN (SELECT u.id FROM public.usuarios u JOIN public.usuarios_roles ur ON ur.user_id = u.auth_user_id AND ur.activo);

  IF copiados = 0 OR borrados <> copiados THEN
    RAISE EXCEPTION 'Copiados % y borrados % no coinciden: no se borra nada.', copiados, borrados;
  END IF;
  IF personal_despues <> personal_antes THEN
    RAISE EXCEPTION 'Se habrían tocado avisos del personal (% → %): no se borra nada.', personal_antes, personal_despues;
  END IF;
  RAISE NOTICE 'Copiados y borrados: %. Avisos propios de clientes que se conservan: %. Avisos del personal intactos: %.', borrados, propios_despues, personal_despues;
  CREATE TEMP TABLE _resumen ON COMMIT DROP AS SELECT borrados AS avisos_borrados, propios_despues AS avisos_propios_conservados, personal_despues AS avisos_personal_intactos;
END $$;

SELECT * FROM _resumen;

COMMIT;

-- Recuperar (si hiciera falta):
-- INSERT INTO public.notificaciones SELECT * FROM respaldo.avisos_filtrados_20261021 ON CONFLICT (id) DO NOTHING;
