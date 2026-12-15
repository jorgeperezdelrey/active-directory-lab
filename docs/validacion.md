# Validación y registro de resultados

[Inicio](../README.md) · [Montaje](instalacion.md) · [Resolución de incidencias](incidencias.md)

## 1. Pruebas que se pueden repetir sin dominio

Desde la raíz del proyecto, en Windows con Windows PowerShell 5.1 o PowerShell 7, ejecuta el primer comando. Para las pruebas del simulador se requiere Node.js 20 o posterior. Abrir la demostración no requiere Node.js.

```powershell
.\tests\Offline.ps1
node --test tests/demo.test.js
```

Las pruebas de PowerShell analizan la sintaxis de todos los archivos `.ps1`. También prueban las direcciones del segmento, entradas inválidas, la matriz de seis permisos, la distinción entre denegación y error de E/S, y el rechazo de configuraciones inconsistentes. No instalan roles.

Las pruebas de interfaz son opcionales. En Windows, con Edge ya instalado, se pueden repetir los pasos que ejecuta [GitHub Actions](../.github/workflows/check.yml).

```powershell
npm install --no-save --ignore-scripts --no-audit --no-fund playwright-core@1.56.1
node --test tests/browser.test.js
```

El navegador recorre las tres respuestas de cada incidencia, cambia de caso, comprueba el contador, reinicia la práctica y verifica que no se han realizado peticiones externas. Las pruebas generan capturas en `evidence` a 1280 y 390 píxeles. En [Actions](https://github.com/jorgeperezdelrey/active-directory-lab/actions) están disponibles como artefacto `simulador` durante siete días tras cada ejecución correcta.

## 2. Pruebas del servidor

Inicia Windows PowerShell como administrador en DC01. Antes de la unión puedes omitir `-WithClient`. Tras la unión usa el comando completo.

```powershell
Set-Location C:\Lab
$dir = Join-Path $env:USERPROFILE 'OficinaEvidencias'
New-Item -ItemType Directory -Path $dir -Force | Out-Null
$out = Join-Path $dir "DC01-$(Get-Date -Format yyyyMMdd-HHmmss).json"
.\scripts\Test-Server.ps1 -Isolated -WithClient -Report $out
```

Se revisan los servicios, las zonas integradas, los registros A/PTR/SRV, el ámbito DHCP y su autorización, las opciones DNS, el vínculo de GPO y sus valores. También se comprueban cuentas, pertenencia a grupos y permisos sobre ambas carpetas. Con `-WithClient` se incluye la OU de PC01 y su concesión. El informe no sustituye la prueba con usuarios.

## 3. Pruebas de acceso efectivo

En PC01 inicia sesión con una cuenta ficticia del dominio. Usa una consola **sin elevar** para conservar la identidad bajo prueba. Ejecuta el bloque completo con cada una de las tres cuentas y cierra sesión entre pruebas.

```powershell
Set-Location C:\Lab
whoami
gpupdate /target:user /force
gpresult /r /scope user
$dir = Join-Path $env:USERPROFILE 'OficinaEvidencias'
New-Item -ItemType Directory -Path $dir -Force | Out-Null
$out = Join-Path $dir "$env:USERNAME-$(Get-Date -Format yyyyMMdd-HHmmss).json"
.\scripts\Test-Client.ps1 -Report $out
```

La prueba valida la concesión DHCP, el DNS, los parámetros de la directiva y la disponibilidad de SYSVOL. A continuación lee el marcador `LEEME.txt` de cada recurso e intenta crear un archivo temporal con un nombre único. Si consigue crearlo, elimina solo ese archivo al terminar.

| Sesión | Pedidos, lectura / escritura | Manuales, lectura / escritura |
| --- | --- | --- |
| Ana | Sí / Sí | Sí / No |
| Leo | No / No | Sí / Sí |
| Inés | Sí / No | Sí / No |

Una denegación esperada cuenta como prueba correcta únicamente cuando el sistema rechaza el acceso. Un problema de conexión o una ruta inexistente producen error. El script arroja un error final si falla cualquier comprobación. `-Report` es opcional, escribe JSON con fecha UTC y evita sobrescribir un archivo.

## 4. Registro para completar después del montaje

**Estado inicial — pendiente de ejecución en las VM.** Sustituye las celdas únicamente con resultados observados.

| Ejecución | Fecha y versión del sistema | Resultado observado | Evidencia |
| --- | --- | --- | --- |
| DC01 tras la unión | Pendiente | Pendiente | Informe del servidor |
| PC01 con Ana | Pendiente | Pendiente | Informe de Ventas |
| PC01 con Leo | Pendiente | Pendiente | Informe de Soporte |
| PC01 con Inés | Pendiente | Pendiente | Informe de Dirección |

Para documentar una incidencia añade síntoma, hipótesis, prueba, corrección y comprobación final con una cuenta de control. Distingue los ensayos de las incidencias reales. Revisa los informes y las capturas antes de compartirlos. No publiques secretos, datos personales ni información de otros entornos.
