# Pruebas

Ejecutar antes de cada publicación.

## Base de datos (`tests/sql`)

```
bash tests/sql/ejecutar.sh
```

Monta un PostgreSQL 16 temporal con un Supabase simulado (auth, storage, realtime, pg_net), aplica
`supabase/01_estructura.sql`, `v5_faltantes.sql` y `v6_modulos.sql` (dos veces, para comprobar que se
pueden repetir) y ejecuta cada `prueba_*.sql`. Cada prueba carga `_datos.sql` dentro de una transacción
que termina en ROLLBACK, así que son independientes.

- `prueba_86.sql`: lista 86, permisos, albaranes (rojo entra, verde sale) y notificación agrupada.
- `prueba_modulos.sql`: catálogo maestro, inventarios (abrir, contar, revisar, cerrar, reabrir), mermas y permisos por módulo.

Para añadir una prueba: crear `tests/sql/prueba_algo.sql` con `begin;`, `\i tests/sql/_datos.sql`,
comprobaciones con `pg_temp.espera(condición, 'mensaje')` o `pg_temp.falla($$sql$$, 'mensaje')`, y `rollback;`.

## Web (`tests/web`)

```
python3 tests/web/prueba_modulos.py
```

Abre `web/index.html` en Chrome/Chromium con Playwright y sustituye `vendor/supabase.js` por
`tests/web/mock_supabase.js` (Supabase en memoria con datos genéricos). Comprueba la pantalla de inicio,
Inventarios, Mermas, el catálogo maestro y los permisos por módulo, y falla si hay errores de JavaScript.
Con `CAPTURAS=/carpeta` guarda capturas de cada pantalla.

```
python3 tests/web/prueba_pedidos.py
```

Recorre el módulo Pedidos (Resumen, Pedidos, 86, Albaranes, Ajustes, Administración), la vista Almacén,
Caducidades y la edición de ubicaciones de inventario; comprueba que cargan todos los archivos de `web/js/`,
que en móvil el nombre del restaurante se ve entero y que en escritorio la barra va en una fila.

```
python3 tests/web/prueba_seguridad.py
```

Importa un Excel real (necesita `openpyxl`) y comprueba la vista previa del catálogo maestro (no aplica hasta
confirmar, columna Baja, aviso de Excel antiguo, «Sobrescribir»), el historial del catálogo, el bloqueo de usuarios,
el historial de usuarios y «Cambiar mi contraseña». `tests/sql/prueba_v7.sql` prueba lo mismo en la base de datos.
