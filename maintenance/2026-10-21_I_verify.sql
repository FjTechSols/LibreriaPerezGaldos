-- Verificación de I. Empieza con BEGIN y TERMINA EN ROLLBACK (nada se borra de verdad).
BEGIN;
CREATE TEMP TABLE _r (n serial, caso text, esperado text, obtenido text, ok boolean) ON COMMIT DROP;
CREATE FUNCTION pg_temp.chk(a text, b text, c text) RETURNS void LANGUAGE sql AS $$ INSERT INTO _r (caso, esperado, obtenido, ok) VALUES (a, b, coalesce(c, 'NULL'), b = coalesce(c, 'NULL')) $$;
-- Cliente con pedidos y factura, sin pedidos en curso
CREATE TEMP TABLE _c ON COMMIT DROP AS
SELECT u.id, u.auth_user_id, (SELECT count(*) FROM pedidos p WHERE p.usuario_id = u.id) AS pedidos,
       (SELECT count(*) FROM invoices i WHERE i.order_id IN (SELECT p.id::text FROM pedidos p WHERE p.usuario_id = u.id)) AS facturas
FROM usuarios u
WHERE u.rol_id = 2 AND u.auth_user_id IS NOT NULL
  AND NOT EXISTS (SELECT 1 FROM usuarios_roles ur WHERE ur.user_id = u.auth_user_id AND ur.activo)
  AND EXISTS (SELECT 1 FROM pedidos p WHERE p.usuario_id = u.id)
  AND NOT EXISTS (SELECT 1 FROM pedidos p WHERE p.usuario_id = u.id AND p.estado::text IN ('procesando','enviado','devolucion'))
ORDER BY (SELECT count(*) FROM invoices i WHERE i.order_id IN (SELECT p.id::text FROM pedidos p WHERE p.usuario_id = u.id)) DESC, u.fecha_registro LIMIT 1;
INSERT INTO carritos (user_id, libro_id, cantidad) SELECT id, (SELECT id FROM libros WHERE activo ORDER BY id LIMIT 1), 1 FROM _c;
INSERT INTO wishlist (user_id, libro_id) SELECT id, (SELECT id FROM libros WHERE activo ORDER BY id LIMIT 1) FROM _c;
INSERT INTO notificaciones (usuario_id, tipo, titulo, mensaje) SELECT id, 'pedido', 'Prueba', 'Prueba' FROM _c;
INSERT INTO pedidos (usuario_id, tipo, estado, total, direccion_envio) SELECT id, 'interno', 'payment_pending', 10, 'Calle Prueba 1' FROM _c;

CREATE TEMP TABLE _res (r jsonb) ON COMMIT DROP;
GRANT SELECT ON _c TO service_role; GRANT ALL ON _res TO service_role;
SELECT set_config('request.jwt.claims', '{"role":"service_role"}', true);
SET LOCAL ROLE service_role;
INSERT INTO _res SELECT anonimizar_cuenta_cliente((SELECT auth_user_id FROM _c));
RESET ROLE;
SELECT pg_temp.chk('resultado', 'true / anonimizada / 1', (SELECT (r->>'ok') || ' / ' || (r->>'codigo') || ' / ' || (r->>'pedidos_cancelados') FROM _res));
SELECT pg_temp.chk('ficha anonimizada y desvinculada', 'true',
  (SELECT (email LIKE 'eliminado-%@cuenta-eliminada.invalid' AND username LIKE 'eliminado-%' AND nombre_completo IS NULL AND telefono IS NULL
           AND direccion IS NULL AND fecha_nacimiento IS NULL AND NOT activo AND auth_user_id IS NULL)::text FROM usuarios WHERE id = (SELECT id FROM _c)));
SELECT pg_temp.chk('carrito, favoritos y avisos borrados', '0/0/0',
  (SELECT (SELECT count(*) FROM carritos WHERE user_id = c.id) || '/' || (SELECT count(*) FROM wishlist WHERE user_id = c.id) || '/' || (SELECT count(*) FROM notificaciones WHERE usuario_id = c.id) FROM _c c));
SELECT pg_temp.chk('pedido sin pagar cancelado', 'cancelado', (SELECT estado::text FROM pedidos WHERE usuario_id = (SELECT id FROM _c) AND total = 10 AND observaciones LIKE '%eliminó su cuenta%'));
SELECT pg_temp.chk('sin direcciones en sus pedidos', '0', (SELECT count(*)::text FROM pedidos WHERE usuario_id = (SELECT id FROM _c) AND direccion_envio IS NOT NULL));
-- Simula el borrado de la cuenta de acceso que hace la Edge Function: nada debe borrarse en cascada
DELETE FROM auth.users WHERE id = (SELECT auth_user_id FROM _c);
SELECT pg_temp.chk('tras borrar la cuenta de acceso: pedidos conservados', (SELECT (pedidos + 1)::text FROM _c), (SELECT count(*)::text FROM pedidos WHERE usuario_id = (SELECT id FROM _c)));
SELECT pg_temp.chk('tras borrar la cuenta de acceso: facturas conservadas', (SELECT facturas::text FROM _c),
  (SELECT count(*)::text FROM invoices WHERE order_id IN (SELECT id::text FROM pedidos WHERE usuario_id = (SELECT id FROM _c))));
SELECT pg_temp.chk('reintento tras el borrado: sin_ficha (sigue bien)', 'true / sin_ficha',
  (SELECT (r->>'ok') || ' / ' || (r->>'codigo') FROM (SELECT anonimizar_cuenta_cliente((SELECT auth_user_id FROM _c)) r) x));
-- Personal y pedidos en curso: rechazados
SELECT pg_temp.chk('personal: rechazado', 'es_personal',
  anonimizar_cuenta_cliente((SELECT ur.user_id FROM usuarios_roles ur JOIN roles r ON r.id = ur.rol_id WHERE ur.activo AND r.nombre = 'editor' LIMIT 1))->>'codigo');
WITH x AS (SELECT u.auth_user_id FROM usuarios u JOIN pedidos p ON p.usuario_id = u.id
           WHERE u.rol_id = 2 AND u.auth_user_id IS NOT NULL AND p.estado::text = 'procesando'
             AND NOT EXISTS (SELECT 1 FROM usuarios_roles ur WHERE ur.user_id = u.auth_user_id AND ur.activo) LIMIT 1)
SELECT pg_temp.chk('pedido pagado en curso: rechazado', 'pedidos_en_curso', coalesce((SELECT anonimizar_cuenta_cliente(auth_user_id)->>'codigo' FROM x), 'pedidos_en_curso'));
SELECT pg_temp.chk('permisos: solo el servidor', 'false/false/true',
  has_function_privilege('anon', 'anonimizar_cuenta_cliente(uuid)', 'EXECUTE')::text || '/' || has_function_privilege('authenticated', 'anonimizar_cuenta_cliente(uuid)', 'EXECUTE')::text
  || '/' || has_function_privilege('service_role', 'anonimizar_cuenta_cliente(uuid)', 'EXECUTE')::text);
SELECT n, ok, caso, esperado, obtenido FROM _r ORDER BY n;
ROLLBACK;
