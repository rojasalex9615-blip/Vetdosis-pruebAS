"""Drive only the isolated emulator's synthetic RCP entry point via adb."""
import re
import subprocess
import sys
import time
import xml.etree.ElementTree as ET


def adb(*args):
    return subprocess.check_output(['adb', *args], text=True)


def locate(label):
    for _ in range(15):
        adb('shell', 'uiautomator', 'dump', '/sdcard/rcp-ui.xml')
        xml = adb('shell', 'cat', '/sdcard/rcp-ui.xml')
        root = ET.fromstring(xml)
        matches = [n for n in root.iter('node')
                   if label in n.get('text', '') or label in n.get('content-desc', '')]
        if matches:
            node = min(matches, key=lambda n: len(n.get('text', '') + n.get('content-desc', '')))
            x1, y1, x2, y2 = map(int, re.findall(r'\d+', node.attrib['bounds']))
            return str((x1 + x2) // 2), str((y1 + y2) // 2)
        time.sleep(1)
    raise RuntimeError(f'Visible UI control missing: {label}')


def tap(label):
    adb('shell', 'input', 'tap', *locate(label))


if not adb('get-serialno').strip().startswith('emulator-'):
    raise RuntimeError('An isolated emulator is required')
tap('Registro de RCP')
if sys.argv[1] == 'capture':
    # Resolve coordinates before starting the live clock to avoid idle waits.
    clock = locate('Iniciar o continuar cronómetro')
    note = locate('Detalle opcional del siguiente evento')
    save = locate('Guardar borrador local')
    adb('shell', 'input', 'tap', *clock)
    adb('shell', 'input', 'tap', *note)
    adb('shell', 'input', 'text', 'Synthetic_UI_note')
    # Hide only the keyboard. Android back is consumed by the IME here.
    adb('shell', 'input', 'keyevent', '111')
    time.sleep(2)
    adb('shell', 'input', 'tap', *save)
