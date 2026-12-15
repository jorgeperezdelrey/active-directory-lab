# Montaje de oficina.test

[Volver al proyecto](../README.md) · [Validación](validacion.md) · [Diagnóstico](incidencias.md)

## 1. Preparar las máquinas

Usa dos instalaciones nuevas. Las imágenes de evaluación de [Windows Server](https://www.microsoft.com/evalcenter/evaluate-windows-server-2025) y [Windows 11 Enterprise](https://www.microsoft.com/evalcenter/evaluate-windows-11-enterprise) se obtienen por separado. Prepara el sistema operativo y copia los archivos antes de aislar la red.

| Parámetro | Servidor | Cliente |
| --- | --- | --- |
| Nombre final | `DC01` | `PC01` |
| Sistema | Windows Server 2022/2025 con experiencia de escritorio | Windows 11 Pro o Enterprise |
| Recursos orientativos | 2 vCPU, 4 GB de RAM, 64 GB | 2 vCPU, 4 GB de RAM, 64 GB y TPM virtual |
| Dirección IPv4 | `192.168.56.10` | Automática |
| Máscara | `255.255.255.0` | Automática |
| DNS IPv4 | `192.168.56.10` | Automático |
| Puerta de enlace | Vacía | Ninguna en el ámbito |

1. En Hyper-V, crea un conmutador de tipo **Privado**. En VirtualBox, elige **Red interna**. Usa el mismo nombre, por ejemplo `OficinaLab`, para los dos adaptadores. Desactiva cualquier servidor DHCP del hipervisor para esa red.
2. Deja una única tarjeta virtual por máquina. Quita NAT, modo puente, conmutadores externos y adaptadores adicionales. No uses la tarjeta del equipo anfitrión.
3. En cada VM, establece el nombre indicado y reinicia. En `ncpa.cpl` abre las propiedades IPv4 y usa los valores de la tabla. Antes de que exista el ámbito, PC01 puede mostrar una dirección `169.254.x.x`.
4. Ajusta la hora en ambas máquinas. Con ellas apagadas, toma un punto de control de cada una antes de crear el dominio. Guarda las dos como un conjunto.
5. Copia la carpeta extraída en `C:\Lab` de ambas VM. Comprueba que existen `C:\Lab\config\lab.json` y `C:\Lab\scripts\Lab.ps1`. En PC01 los usuarios del dominio necesitan permiso de lectura sobre el código.

Ejecuta `Get-NetAdapter` e `ipconfig /all` en cada VM. El parámetro `-Isolated` declara que has verificado el aislamiento en el hipervisor. Los scripts comprueban nombres, modelo virtual, adaptador y ausencia de ruta por defecto. Estas comprobaciones no permiten saber físicamente dónde está conectado el conmutador.

## 2. Preparar PowerShell

En cada VM abre **Windows PowerShell 5.1 de 64 bits** como administrador para los pasos de instalación. Revisa antes el código. Si el ZIP procede de Internet y está marcado como descargado, desbloquea el ZIP desde sus propiedades antes de extraerlo, solo después de comprobar el origen. Respeta las directivas de ejecución del equipo.

```powershell
Set-Location C:\Lab
$PSVersionTable.PSVersion
.\tests\Offline.ps1
```

El último comando no necesita roles de Windows Server. Si falla, revisa el contenido de la carpeta antes de continuar.

## 3. Crear el bosque en DC01

Con una cuenta de administrador local y una contraseña robusta, ejecuta el primer paso.

```powershell
Set-Location C:\Lab
.\scripts\01-Forest.ps1 -Isolated
```

El asistente de AD DS te pide una contraseña de restauración de servicios de directorio (DSRM). Guárdala fuera del repositorio y acepta el reinicio previsto. Si el instalador de características pide reiniciar antes de la promoción, reinicia y vuelve a ejecutar el paso 01. Una vez creado el bosque, continúa con el paso 02.

Inicia sesión con la cuenta administrativa del nuevo dominio `OFICINA`. Espera al arranque de DNS y de los servicios de directorio. Comprueba que el DNS del servidor apunta a sí mismo.

```powershell
Get-Service NTDS,DNS,Netlogon
Resolve-DnsName DC01.oficina.test -Server 192.168.56.10 -Type A
Get-ADDomain | Select-Object DNSRoot,NetBIOSName
```

La dirección esperada es `192.168.56.10` y el nombre DNS es `oficina.test`.

## 4. Configurar usuarios, red y recursos en DC01

Ejecuta cada paso por separado y detente si aparece un error. Utiliza la cuenta administrativa del laboratorio con permisos para autorizar DHCP en el bosque.

```powershell
Set-Location C:\Lab
.\scripts\02-Directory.ps1 -Isolated
.\scripts\03-Network.ps1 -Isolated
.\scripts\04-PolicyShares.ps1 -Isolated
.\scripts\Test-Server.ps1 -Isolated
```

- **02** pide tres claves distintas de al menos 14 caracteres que cumplan la complejidad del dominio. No reutilices credenciales personales. Los objetos quedan en `Laboratorio`, con subunidades `Usuarios`, `Grupos` y `Equipos`.
- **03** crea el PTR de DC01, autoriza el servidor e instala el ámbito `.100–.149` con concesiones de ocho horas. La opción 006 anuncia el DNS y la 015 anuncia el sufijo `oficina.test`. Se omite la opción 003 porque no hay router.
- **04** crea la GPO `LAB - Protector de pantalla`, vinculada únicamente a la OU Usuarios. Activa `scrnsave.scr` tras 600 segundos de inactividad. Crea `Pedidos` y `Manuales` bajo `C:\OficinaLab`, con un archivo ficticio en cada carpeta.
- **Test-Server** comprueba el estado antes de incorporar PC01. Si una comprobación falla, corrígela y repite la prueba.

## 5. Unir PC01

En el cliente, con el administrador local y el DNS configurado en automático, renueva la concesión. Espera unos minutos si el servicio DHCP acaba de autorizarse.

```powershell
Set-Location C:\Lab
ipconfig /renew
ipconfig /all
Resolve-DnsName _ldap._tcp.dc._msdcs.oficina.test -Type SRV
.\scripts\05-JoinClient.ps1 -Isolated
```

Usa una cuenta del dominio con permiso para unir el equipo a la OU Equipos. Introduce el usuario con el formato `OFICINA\usuario`, sustituyendo `usuario` por la cuenta autorizada. Confirma la unión y el reinicio.

En DC01 ejecuta `.\scripts\Test-Server.ps1 -Isolated -WithClient`. En PC01 inicia sesión como `OFICINA\ana.rios` y sigue la [prueba de usuario](validacion.md). Repite la prueba con las otras dos cuentas y cierra la sesión anterior cada vez.

## 6. Repetir o retirar la práctica

- El paso 01 se reserva para un servidor independiente. El 02 conserva las contraseñas de las cuentas habilitadas. Si una cuenta de la OU está deshabilitada, el paso 02 pide una contraseña nueva y la habilita. Añade las pertenencias previstas sin retirar otras.
- El paso 03 puede reiniciar el servicio DHCP y volver a activar el ámbito. El paso 04 vuelve a configurar la directiva y conserva las ACL de los recursos ya creados. Ante una carpeta huérfana o un nombre en conflicto, investiga antes de continuar.
- Para ensayar incidencias, guarda otro punto de control coordinado tras validar ambas máquinas. Para volver al inicio, apaga las dos y restaura el par de puntos de control creados antes de la promoción. No conectes el servidor DHCP a otra red.

## Referencias de Microsoft

[Crear un bosque](https://learn.microsoft.com/en-us/powershell/module/addsdeployment/install-addsforest) · [Configurar DHCP](https://learn.microsoft.com/en-us/windows-server/networking/technologies/dhcp/quickstart-install-configure-dhcp-server) · [Zona DNS inversa](https://learn.microsoft.com/en-us/powershell/module/dnsserver/add-dnsserverprimaryzone) · [Configurar valores de GPO](https://learn.microsoft.com/en-us/powershell/module/grouppolicy/set-gpregistryvalue) · [Compartir por SMB](https://learn.microsoft.com/en-us/powershell/module/smbshare/new-smbshare)
