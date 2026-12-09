-- Cambia TU_USUARIO por el usuario con el que te registraste (en minúsculas) y pulsa Run.
update public.miembros
   set rol = 'admin', estado = 'activo'
 where usuario = 'TU_USUARIO';
select usuario, nombre, rol, estado from public.miembros;
