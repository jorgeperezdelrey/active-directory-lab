# Cinco incidencias de soporte

[Inicio](../README.md) · [Simulador](../demo/index.html) · [Registro de resultados](validacion.md)

Cada caso describe una **situación ficticia**. Puedes resolverlos desde el HTML local sin alterar ningún equipo. En las VM, usa las consultas para comparar un entorno sano con las pistas del ejercicio. Antes de cambiar la configuración de una VM, toma un punto de control de las dos y verifica que están aisladas.

## INC-01 · PC01 no encuentra el dominio

**Aviso.** El usuario puede alcanzar DC01 por dirección IP. Al intentar unir el equipo, Windows no localiza el dominio.

**Pista.** El cliente consulta `192.168.56.99`. El servidor previsto es `192.168.56.10`.

```powershell
# PC01
ipconfig /all
Resolve-DnsName DC01.oficina.test -Server 192.168.56.10 -Type A
Resolve-DnsName _ldap._tcp.dc._msdcs.oficina.test -Type SRV
# DC01
Get-DhcpServerv4OptionValue -ScopeId 192.168.56.0 -OptionId 6
```

**Diagnóstico.** El registro A consultado directamente permite comprobar el DNS de DC01. La consulta SRV sin servidor explícito prueba también la configuración del cliente.

**Corrección y cierre.** Si la opción 006 anuncia el DNS correcto, revisa la asignación manual del adaptador de PC01. Restablece el DNS automático. Si la opción es incorrecta, corrige el ámbito del laboratorio y renueva la concesión del cliente. Comprueba que la consulta SRV devuelve `DC01.oficina.test` antes de unirlo al dominio.

## INC-02 · El cliente obtiene una dirección 169.254.x.x

**Aviso.** PC01 arranca sin una dirección de la red de la oficina.

```powershell
# DC01
Get-Service DHCPServer
Get-DhcpServerInDC
Get-DhcpServerv4Scope
Get-DhcpServerv4ScopeStatistics -ScopeId 192.168.56.0
```

**Diagnóstico.** La dirección local de enlace es una pista de que el cliente no ha obtenido una concesión. En la simulación el ámbito figura como `InActive`. Otras causas posibles son un conmutador distinto o un ámbito agotado.

**Corrección y cierre.** Tras confirmar que ambas VM comparten una red privada sin otro DHCP, activa el ámbito OficinaLab desde la consola DHCP. En PC01 ejecuta `ipconfig /renew`. Comprueba que recibe una IP entre `.100` y `.149` y que DC01 muestra la concesión activa.

## INC-03 · Ana abre Pedidos pero no guarda cambios

**Aviso.** El grupo de Ventas debe poder modificar los pedidos. Ana puede abrir el archivo de prueba y no puede crear uno nuevo.

```powershell
# PC01, en la sesion de Ana
whoami /groups
# DC01
Get-ADGroupMember DL_Pedidos_Modify -Recursive
Get-SmbShareAccess -Name Pedidos
(Get-Acl C:\OficinaLab\Pedidos).Access |
    Select-Object IdentityReference,FileSystemRights,AccessControlType
```

**Diagnóstico.** El caso muestra `Modify` en NTFS y `Read` en SMB. La ruta de red exige que las dos capas permitan la operación. Ver solo los permisos de la carpeta local no basta.

**Corrección y cierre.** Ajusta el permiso de recurso compartido de `OFICINA\DL_Pedidos_Modify` a `Change`. Conserva los demás grupos. Comprueba que Ana escribe, Inés solo lee y Leo sigue sin acceso. El paso 04 preserva las ACL ya existentes, de modo que repetirlo no corrige esta incidencia.

## INC-04 · La GPO no llega a Inés

**Aviso.** Ana recibe el protector de pantalla en PC01. Inés no recibe la misma directiva.

```powershell
# DC01
Get-ADUser ines.vera | Select-Object DistinguishedName
Get-GPInheritance -Target 'OU=Usuarios,OU=Laboratorio,DC=oficina,DC=test'
# PC01, en la sesion de Ines
gpresult /r /scope user
Get-ItemProperty 'HKCU:\Software\Policies\Microsoft\Windows\Control Panel\Desktop'
```

**Diagnóstico.** La cuenta del ejemplo se encuentra en `CN=Users` y la GPO solo está vinculada a `OU=Usuarios,OU=Laboratorio`. El problema afecta al ámbito de usuario.

**Corrección y cierre.** Valida el destino previsto de la cuenta y muévela a la OU Usuarios del laboratorio. Tras iniciar una sesión nueva, ejecuta `gpupdate /target:user /force`. Comprueba en `gpresult` el nombre de la GPO y en el registro los valores `ScreenSaveActive = 1`, `ScreenSaveTimeOut = 600` y `SCRNSAVE.EXE = scrnsave.scr`.

## INC-05 · Leo todavía no puede modificar Manuales

**Aviso.** Soporte acaba de incorporar a Leo. El directorio refleja el alta mientras su sesión anterior sigue abierta.

```powershell
# DC01
Get-ADGroupMember GG_Soporte
Get-ADGroupMember DL_Manuales_Modify -Recursive
# PC01, en la sesion de Leo
whoami /groups
```

**Diagnóstico.** La pertenencia figura en el directorio, pero el token de la sesión no incluye el cambio. Conviene comparar los dos antes de tocar los permisos.

**Corrección y cierre.** Guarda el trabajo, cierra la sesión de Leo y vuelve a entrar. Comprueba `GG_Soporte` con `whoami /groups`. Ejecuta `Test-Client.ps1` y verifica que puede modificar Manuales y que Pedidos continúa denegado.

## Ejemplo de nota de cierre

> **Ejemplo ficticio INC-03.** Ventas podía leer Pedidos y no podía crear archivos. El grupo tenía modificación en NTFS y solo lectura en SMB. Se corrigió el permiso SMB del grupo. Para cerrar el caso se deben confirmar las pruebas con Ana, Inés y Leo y adjuntar los resultados del laboratorio.
