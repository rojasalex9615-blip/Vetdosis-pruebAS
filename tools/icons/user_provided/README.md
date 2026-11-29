# Iconos proporcionados por Ale

Se conservan los SVG originales recibidos el 29 de noviembre de 2026:

- `quick_actions.svg` — archivo 1000361455.svg, rayo del acceso flotante. SHA-256: `3562853765e3b7a45497e9a27678481bfed391ba6f1575599b4166cd4a6719ca`.
- `calculator.svg` — archivo 1000361441.svg, calculadora. SHA-256: `2e9d486d8fe06771156b5f3c64eba7246c506b9c91b7bf1432143b01e72d4d30`.

Los dibujos se normalizan en `../svg/` a un lienzo 24 × 24, con trazados absolutos y respetando transformaciones, proporciones y huecos. La calculadora reemplaza los dibujos de `calculator` y `math_ops`; el rayo usa el nuevo código estable `quick_actions`. Los colores los determina el tema de la app.

La fuente y el archivo Dart se generan mediante `python3 tools/icons/build_font.py`; no se editan a mano. Se comprobaron los códigos existentes y los contornos de todos los glifos ajenos al cambio: permanecen iguales.

El SVG 1000361451.svg de cubrebocas no se incorporó: Ale indicó que fue un archivo equivocado.

- `medicine_bottle.svg` — archivo corregido 1000361443.svg, frasco con huella confirmado por Ale para fármacos/vademécum. SHA-256: `db4ec6fa03fc115a8a6a26d94a0a1dd87de577fde7098689cad470adcce3593b`. Reemplaza el dibujo `medicine_bottle`, conservando su código. Vademécum utiliza también este icono; principio activo conserva las cápsulas.
