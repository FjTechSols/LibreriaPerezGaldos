-- =====================================================================================
-- I · Borrado de cuenta del cliente (exigido por Google Play; usado por web y app)
--
-- La función de borrado anterior (delete-own-account v1) eliminaba también pedidos y
-- facturas, que deben conservarse por obligación legal. Además, borrar la cuenta de
-- acceso (auth.users) borra en cascada la ficha de usuarios y con ella todos sus pedidos.
--
-- anonimizar_cuenta_cliente(auth_user_id), solo para el servidor (service_role):
--   · rechaza cuentas del personal y clientes con pedidos pagados en curso
--     (procesando, enviado, devolución): primero deben recibirlos;
--   · cancela sus pedidos web sin pagar y sus reservas activas;
--   · borra carrito, favoritos y avisos; quita la dirección de sus pedidos;
--   · anonimiza la ficha (sin nombre, email, teléfono, dirección…) y la desvincula de la
--     cuenta de acceso, para que al borrar esta no se borren en cascada sus pedidos;
--   · conserva pedidos y facturas (las facturas mantienen sus datos fiscales).
-- La Edge Function delete-own-account la llama y después borra la cuenta de acceso
-- (las reseñas se borran en cascada con ella).
-- =====================================================================================
BEGIN;

CREATE OR REPLACE FUNCTION public.anonimizar_cuenta_cliente(p_auth_user_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'pg_temp'
AS $function$
DECLARE
  u record;
  v_en_curso int[];
  v_cancelados int;
  v_conservados int;
BEGIN
  IF p_auth_user_id IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'codigo', 'sin_usuario');
  END IF;
  SELECT * INTO u FROM public.usuarios WHERE auth_user_id = p_auth_user_id FOR UPDATE;
  IF NOT FOUND THEN
    -- Ya anonimizada (reintento) o cuenta sin ficha: solo falta borrar la cuenta de acceso.
    RETURN jsonb_build_object('ok', true, 'codigo', 'sin_ficha');
  END IF;

  IF u.rol_id IS DISTINCT FROM (SELECT id FROM public.roles WHERE nombre = 'usuario')
     OR EXISTS (SELECT 1 FROM public.usuarios_roles ur WHERE ur.user_id = p_auth_user_id AND ur.activo) THEN
    RETURN jsonb_build_object('ok', false, 'codigo', 'es_personal');
  END IF;

  SELECT array_agg(id ORDER BY id) INTO v_en_curso FROM public.pedidos
   WHERE usuario_id = u.id AND estado::text IN ('procesando', 'enviado', 'devolucion');
  IF v_en_curso IS NOT NULL THEN
    RETURN jsonb_build_object('ok', false, 'codigo', 'pedidos_en_curso', 'pedidos', to_jsonb(v_en_curso));
  END IF;

  -- Pedidos web sin pagar: se cancelan (no se había descontado stock).
  UPDATE public.pedidos
     SET estado = 'cancelado',
         observaciones = concat_ws(E'\n', nullif(observaciones, ''), 'Cancelado automáticamente: el cliente eliminó su cuenta.')
   WHERE usuario_id = u.id AND tipo = 'interno' AND estado::text IN ('pending_verification', 'payment_pending', 'pendiente');
  GET DIAGNOSTICS v_cancelados = ROW_COUNT;

  UPDATE public.reservas SET estado = 'cancelada', updated_at = now()
   WHERE usuario_id = u.id AND estado IN ('pendiente', 'confirmada');
  DELETE FROM public.carritos WHERE user_id = u.id;
  DELETE FROM public.wishlist WHERE user_id = u.id;
  DELETE FROM public.notificaciones WHERE usuario_id = u.id;
  UPDATE public.pedidos SET direccion_envio = NULL WHERE usuario_id = u.id AND direccion_envio IS NOT NULL;
  SELECT count(*) INTO v_conservados FROM public.pedidos WHERE usuario_id = u.id;

  UPDATE public.usuarios
     SET email = 'eliminado-' || u.id || '@cuenta-eliminada.invalid',
         username = 'eliminado-' || left(replace(u.id::text, '-', ''), 12),
         nombre = NULL, nombre_completo = NULL, telefono = NULL, direccion = NULL,
         ciudad = NULL, codigo_postal = NULL, fecha_nacimiento = NULL,
         activo = false, auth_user_id = NULL
   WHERE id = u.id;

  RETURN jsonb_build_object('ok', true, 'codigo', 'anonimizada', 'pedidos_cancelados', v_cancelados, 'pedidos_conservados', v_conservados);
END;
$function$;

REVOKE ALL ON FUNCTION public.anonimizar_cuenta_cliente(uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.anonimizar_cuenta_cliente(uuid) TO service_role;

NOTIFY pgrst, 'reload schema';

COMMIT;

-- Marcha atrás: DROP FUNCTION IF EXISTS public.anonimizar_cuenta_cliente(uuid);
