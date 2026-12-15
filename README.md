# Active Directory · Laboratorio de soporte IT

[![Validar laboratorio](https://github.com/jorgeperezdelrey/active-directory-lab/actions/workflows/check.yml/badge.svg)](https://github.com/jorgeperezdelrey/active-directory-lab/actions/workflows/check.yml)

**¿Por qué Ana puede leer los pedidos, pero no guardar uno nuevo?** En este laboratorio se sigue una incidencia desde el puesto de trabajo hasta los permisos del servidor. Se puede practicar el diagnóstico en el navegador o montar el dominio de prueba con PowerShell.

**[Probar el simulador en español](https://jorgeperezdelrey.github.io/active-directory/)** · **[Try the simulator in English](https://jorgeperezdelrey.github.io/active-directory/en.html)**

[Guía de instalación](docs/instalacion.md) · [Simulador sin conexión](demo/index.html) · [Casos y soluciones](docs/incidencias.md) · [Pruebas y evidencias](docs/validacion.md)

![DC01 sirve Active Directory, GPO, DNS, DHCP y archivos a PC01 a través de una red virtual privada](docs/topologia.svg)

## Probarlo en dos minutos

Abre el [simulador en el navegador](https://jorgeperezdelrey.github.io/active-directory/) y elige una incidencia. Si prefieres usarlo sin conexión, descarga el repositorio con **Code → Download ZIP**, extrae los archivos y abre [demo/index.html](demo/index.html) en un navegador. También puedes abrir el archivo en GitHub y elegir **Download raw file**. No requiere instalar software ni introducir credenciales.

Hay cinco incidencias con pistas y decisiones de diagnóstico. Cada resolución explica la causa y propone una comprobación final. Los datos del simulador son ficticios.

[![Vista de la mesa de soporte con el caso DNS y tres posibles decisiones](docs/simulador.png)](https://jorgeperezdelrey.github.io/active-directory/)

## Montar el dominio

Se necesitan dos máquinas virtuales desechables, una con Windows Server 2022 o 2025 y otra con Windows 11 Pro. Antes de ejecutar los scripts, prepara la [red privada y los puntos de control](docs/instalacion.md). El servidor ofrece DHCP. **Mantén las dos máquinas fuera de la red doméstica o de empresa.**

| Paso | Equipo | Qué hace |
| --- | --- | --- |
| [01](scripts/01-Forest.ps1) | DC01 | Instala AD DS y DNS, crea el bosque `oficina.test` y reinicia. |
| [02](scripts/02-Directory.ps1) | DC01 | Organiza las OU, crea tres usuarios ficticios y asigna los grupos de seguridad. |
| [03](scripts/03-Network.ps1) | DC01 | Configura la zona DNS inversa, el registro PTR y un ámbito DHCP con 50 direcciones. |
| [04](scripts/04-PolicyShares.ps1) | DC01 | Vincula una GPO a Usuarios y configura permisos SMB y NTFS para dos recursos. |
| [05](scripts/05-JoinClient.ps1) | PC01 | Comprueba DHCP y DNS antes de unir la estación a la OU Equipos. |

## Quién puede hacer qué

Los permisos siguen el modelo **AGDLP**. Cada cuenta pertenece a un grupo global de departamento. Un grupo local de dominio reúne los departamentos que necesitan un determinado permiso sobre un recurso.

Por ejemplo, `ana.rios` → `GG_Ventas` → `DL_Pedidos_Modify` → cambio en SMB y modificación en NTFS.

| Cuenta ficticia | Departamento | `\\DC01\Pedidos` | `\\DC01\Manuales` |
| --- | --- | --- | --- |
| `ana.rios` | Ventas | Modificar | Leer |
| `leo.mora` | Soporte | Sin acceso | Modificar |
| `ines.vera` | Dirección | Leer | Leer |

La [configuración](config/lab.json) no contiene claves. Las contraseñas se solicitan durante el montaje. No se asignan permisos administrativos a las cuentas de prueba.

## Qué se comprueba

- **Sin máquinas virtuales.** GitHub Actions comprueba la sintaxis de PowerShell, el rango DHCP, la matriz de permisos y los cinco casos del navegador.
- **En DC01.** [Test-Server.ps1](scripts/Test-Server.ps1) revisa servicios, DNS, DHCP, GPO, grupos y ambas capas de permisos.
- **En PC01.** [Test-Client.ps1](scripts/Test-Client.ps1) comprueba la directiva del usuario y prueba la lectura y la escritura por red con cada identidad. Una ruta que no responde se registra como fallo.

El estado de CI corresponde a las pruebas sin conexión al dominio. La instalación real requiere ejecutar las comprobaciones en ambas máquinas. El repositorio incluye una [plantilla de resultados](docs/validacion.md) para documentar esa ejecución.

> **Alcance.** AD DS, DHCP y los archivos se concentran en DC01 para usar solo dos máquinas. Es un entorno educativo aislado, sin redundancia, diseñado para poder volver al punto de partida.
