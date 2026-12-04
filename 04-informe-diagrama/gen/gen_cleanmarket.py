#!/usr/bin/env python3
"""
Diagrama TO-BE CleanMarket Fintech SpA (EFT ARY1102) -> draw.io.
Copia adaptada de gen_aws_tobe.py (skill aws-diagrama-tobe): misma composicion
(titulo, fila superior fuera de la VPC, VPC con AZ a/b, rotulos de capa a la izquierda,
route tables a la derecha, pie con SG y flujo), pero con EKS en vez de ASG, RDS Multi-AZ,
Lambda en VPC, VPC Endpoint DynamoDB y columna de servicios regionales fuera de la VPC.
Fuente de verdad: docs/00-contrato-arquitectura.md.
Uso: python gen_cleanmarket.py salida.drawio
"""
import sys
from xml.sax.saxutils import escape

PAL = {
    "verde":  {"fill": "#E9F3DF", "stroke": "#3F8F29", "text": "#2E6B1E"},
    "azul":   {"fill": "#E6F0FA", "stroke": "#1F6FB2", "text": "#0B4F79"},
    "morado": {"fill": "#EFE6F7", "stroke": "#7D3C98", "text": "#5A2D82"},
    "rojo":   {"fill": "#FDECEE", "stroke": "#DD344C", "text": "#7D0000"},
    "naranja": {"fill": "#FFF3E0", "stroke": "#D86613", "text": "#7A3A00"},
}
DARK = "#16324F"
NET = "#8C4FFF"
COMP = "#ED7100"
STOR = "#3F8F29"
DBBLUE = "#2E5BBA"
INTEG = "#E7157B"
S3C = "#7AA116"
GREY = "#5A6B7B"
W = 1900

cells = []
geo = {}
_n = [1]


def nid():
    _n[0] += 1
    return f"n{_n[0]}"


def _val(s):
    return escape(str(s).replace("\n", "<br>"), {'"': "&quot;"})


def vertex(value, style, x, y, w, h):
    i = nid()
    geo[i] = (x, y, w, h)
    cells.append(f'<mxCell id="{i}" value="{_val(value)}" style="{style}" vertex="1" parent="1">'
                 f'<mxGeometry x="{x}" y="{y}" width="{w}" height="{h}" as="geometry"/></mxCell>')
    return i


def anchor(c, fx, fy):
    x, y, w, h = geo[c]
    return (x + fx * w, y + fy * h)


def fr(c, px, py):
    """fraccion de un punto absoluto respecto a la celda"""
    x, y, w, h = geo[c]
    return ((px - x) / w, (py - y) / h)


def edge(src, dst, s_pt, t_pt, via=(), style="", label=""):
    """Polilinea ortogonal. s_pt / t_pt = puntos absolutos de salida/entrada sobre el borde de src/dst."""
    i = nid()
    sx, sy = fr(src, *s_pt)
    tx, ty = fr(dst, *t_pt)
    path = [s_pt] + list(via) + [t_pt]
    for a, b in zip(path, path[1:]):
        assert abs(a[0] - b[0]) < 0.6 or abs(a[1] - b[1]) < 0.6, f"segmento no ortogonal {a}->{b} en {label or src}"
    base = ("edgeStyle=none;rounded=0;html=1;fontSize=11;fontColor=#232F3E;endArrow=block;endFill=1;"
            "strokeWidth=2;strokeColor=#232F3E;")
    pts = ""
    if via:
        pts = '<Array as="points">' + "".join(f'<mxPoint x="{px}" y="{py}"/>' for px, py in via) + "</Array>"
    cons = f"exitX={sx:.4f};exitY={sy:.4f};entryX={tx:.4f};entryY={ty:.4f};exitPerimeter=0;entryPerimeter=0;"
    cells.append(f'<mxCell id="{i}" value="{_val(label)}" style="{base}{cons}{style}" edge="1" parent="1" source="{src}" target="{dst}">'
                 f'<mxGeometry relative="1" as="geometry">{pts}</mxGeometry></mxCell>')
    return i


def icon(res, fill, extra="", fs=12):
    return ("sketch=0;outlineConnect=0;fontColor=#232F3E;gradientColor=none;"
            f"fillColor={fill};strokeColor=none;dashed=0;verticalLabelPosition=bottom;"
            f"verticalAlign=top;align=center;html=1;fontSize={fs};fontStyle=1;aspect=fixed;"
            f"shape=mxgraph.aws4.resourceIcon;resIcon=mxgraph.aws4.{res};{extra}")


GRP_PTS = ("points=[[0,0],[0.25,0],[0.5,0],[0.75,0],[1,0],[1,0.25],[1,0.5],[1,0.75],[1,1],"
           "[0.75,1],[0.5,1],[0.25,1],[0,1],[0,0.75],[0,0.5],[0,0.25]];")


def group(gr_icon, stroke, fill, font, dashed=0, fs=13):
    return (GRP_PTS + "outlineConnect=0;gradientColor=none;html=1;whiteSpace=wrap;"
            f"fontSize={fs};fontStyle=1;container=0;pointerEvents=0;collapsible=0;recursiveResize=0;"
            f"shape=mxgraph.aws4.group;grIcon=mxgraph.aws4.{gr_icon};grStroke=1;strokeColor={stroke};"
            f"fillColor={fill};verticalAlign=top;align=left;spacingLeft=30;fontColor={font};dashed={dashed};strokeWidth=2;")


def box(fill, stroke, font, fs=12, align="left", valign="top", dashed=0, bold=1, rounded=1, extra=""):
    return (f"rounded={rounded};whiteSpace=wrap;html=1;fillColor={fill};strokeColor={stroke};fontColor={font};"
            f"fontSize={fs};fontStyle={bold};align={align};verticalAlign={valign};spacing=8;dashed={dashed};strokeWidth=1.5;{extra}")


def text(fs=12, color=DARK, align="left", bold=0, valign="top", bg=None):
    s = f"text;html=1;whiteSpace=wrap;fontSize={fs};fontColor={color};align={align};verticalAlign={valign};fontStyle={bold};spacing=0;"
    if bg:
        s += f"fillColor={bg};"
    return s


def lbl(t, cx, cy, w=100, h=16, fs=11, bold=1, color="#232F3E"):
    """etiqueta de flecha con fondo blanco centrada en (cx, cy)"""
    return vertex(t, text(fs, color, "center", bold, "middle", "#FFFFFF"), cx - w / 2, cy - h / 2, w, h)


# ----------------------------------------------------------------------------
def build():
    p1, p2, p3 = PAL["verde"], PAL["azul"], PAL["morado"]

    vertex("CleanMarket Fintech SpA: arquitectura TO-BE en AWS (us-east-1)", text(24, DARK, "center", 1), 0, 8, W, 36)
    vertex("VPC de 3 capas + EKS + RDS MySQL Multi-AZ, con flujo serverless de carrito y órdenes (AWS Academy Learner Lab, rol LabRole)",
           text(15, "#1F3A5F", "center", 0), 0, 46, W, 24)

    # ------------------------------------------------------------ fila superior
    s3 = vertex("S3 Static Website\n(frontend)", icon("s3", S3C), 40, 120, 56, 56)
    usr = vertex("Usuarios\n(navegador)", icon("users", DARK), 210, 120, 56, 56)
    apigw = vertex("API Gateway REST\n(stage prod)", icon("api_gateway", INTEG), 400, 120, 56, 56)
    igw = vertex("", icon("internet_gateway", NET), 604, 117, 62, 62)
    vertex("Internet Gateway\n(IGW)", text(12, "#232F3E", "left", 1, "middle"), 674, 135, 130, 32)

    edge(usr, s3, anchor(usr, 0, .5), anchor(s3, 1, .5), label="HTTP 80")
    edge(usr, apigw, anchor(usr, 1, .5), anchor(apigw, 0, .5), label="HTTPS 443")
    edge(apigw, igw, anchor(apigw, 1, .5), anchor(igw, 0, .5), label="HTTP 80 +\nX-Origin-Verify")

    # ECR (caja punteada, como la referencia)
    ecr = vertex("", box("#FFFFFF", "#9E9E9E", DARK, dashed=1), 830, 118, 300, 80)
    vertex("", icon("ecr", COMP), 846, 130, 56, 56)
    vertex("Amazon ECR\nimágenes de los 4 microservicios", text(12, "#232F3E", "left", 1, "middle"), 912, 126, 214, 64)

    # ------------------------------------------------------------ VPC y AZ
    vertex("VPC cleanmarket 10.36.0.0/22", group("group_vpc", "#3F8F29", "#FFFFFF", "#2E6B1E", fs=15), 20, 300, 1360, 850)
    AZX = [210, 660]
    AZW = 400
    azl = ["us-east-1a", "us-east-1b"]
    for k in range(2):
        vertex(azl[k], "rounded=0;whiteSpace=wrap;html=1;fillColor=none;strokeColor=#1F6FB2;dashed=1;dashPattern=8 4;"
               "fontSize=15;fontStyle=1;align=left;verticalAlign=top;spacing=8;fontColor=#1F6FB2;strokeWidth=2;",
               AZX[k], 340, AZW, 795)

    # rotulos de capa
    L1, L2, L3 = (388, 152), (572, 348), (960, 160)
    layers = [
        ("Capa 1 PÚBLICA\npub-0 · pub-1", p1, L1),
        ("Capa 2 PRIVADA APP\napp-0 · app-1", p2, L2),
        ("Capa 3 PRIVADA DATA\ndata-0 · data-1", p3, L3),
    ]
    for (t, pal, (y, h)) in layers:
        vertex(t, box(pal["fill"], "none", pal["text"], fs=14, align="left", valign="middle"), 30, y, 170, h)

    # route tables (derecha)
    vertex("RT pública (pub-0, pub-1)\n0.0.0.0/0 → IGW", box(p1["fill"], "none", p1["text"], fs=13, valign="middle"), 1100, 423, 270, 74)
    vertex("RT APP (app-0, app-1)\n0.0.0.0/0 → NAT\npl-dynamodb → vpce", box(p2["fill"], "none", p2["text"], fs=13, valign="middle"), 1100, 590, 270, 84)
    vertex("RT DATA (data-0, data-1)\nsolo ruta local 10.36.0.0/22", box(p3["fill"], "none", p3["text"], fs=13, valign="middle"), 1100, 1000, 270, 74)

    # subredes
    def subnet(nombre, cidr, pal, k, y, h):
        return vertex(f"{nombre}\n{cidr}", group("group_security_group", pal["stroke"], pal["fill"], pal["text"], fs=13),
                      AZX[k] + 10, y, AZW - 20, h)

    subnet("pub-0", "10.36.0.0/25", p1, 0, 388, 152)
    subnet("pub-1", "10.36.0.128/25", p1, 1, 388, 152)
    subnet("app-0", "10.36.1.0/25", p2, 0, 572, 348)
    subnet("app-1", "10.36.1.128/25", p2, 1, 572, 348)
    subnet("data-0", "10.36.2.0/25", p3, 0, 960, 160)
    subnet("data-1", "10.36.2.128/25", p3, 1, 960, 160)

    # ------------------------------------------------------------ Capa 1: ALB y NAT
    alb = vertex("", icon("application_load_balancer", NET), 604, 398, 62, 62)
    vertex("ALB internet-facing\n(HTTP 80, Ingress EKS Auto Mode)\nsolo acepta el header\nX-Origin-Verify de API Gateway",
           text(11, DARK, "left", 1), 676, 432, 215, 64)
    nat = vertex("", icon("nat_gateway", NET), 420, 410, 52, 52)
    vertex("NAT Gateway ÚNICO + EIP\nexcepción Lab: 1 NAT/EIP", text(11, "#B34700", "right", 1), 228, 428, 188, 34)

    edge(igw, alb, anchor(igw, .5, 1), anchor(alb, .5, 0))
    lbl("HTTP 80 + X-Origin-Verify", 635, 282, 160)
    # ECR -> NAT (cruza IGW->ALB con salto)
    edge(ecr, nat, anchor(ecr, .5, 1), anchor(nat, .5, 0), via=[(980, 262), (446, 262)],
         style="dashed=1;jumpStyle=arc;jumpSize=10;")
    lbl("Descarga de imágenes (HTTPS 443 vía NAT)", 760, 246, 232, 16, 11, 1)

    # ------------------------------------------------------------ Capa 2: EKS
    eks = vertex("", box("#FFF3E0", "#D86613", "#D86613", dashed=1, rounded=0, extra="dashPattern=8 4;strokeWidth=2;opacity=60;"), 240, 616, 790, 190)
    vertex("", icon("eks", COMP), 615, 708, 40, 40)
    vertex("EKS managed node group t3.medium (2-4) + HPA 2-5", text(14, "#D86613", "center", 1, "middle"), 340, 750, 590, 20)
    vertex("HPA al 70% CPU · requests 100m / limits 250m · nodos sin autoscaler (máximo 4 manual)",
           text(10, "#7A3A00", "center", 0, "middle"), 300, 770, 670, 16)
    pods = ["get-products :3001", "create-product :3002", "update-product :3003", "delete-product :3004"]
    for k, gx in enumerate((300, 750)):
        vertex("", icon("ec2", COMP), gx - 56, 650, 44, 44)
        vertex("nodo t3.medium\nx86", text(9, DARK, "center", 1), gx - 72, 696, 76, 26)
        for j, pname in enumerate(pods):
            px = gx + (j % 2) * 134
            py = 634 + (j // 2) * 44
            vertex(pname, box("#FFFFFF", "#1F6FB2", DARK, fs=10, align="center", valign="middle", extra="spacing=2;"), px, py, 126, 34)

    # Lambda procesar-orden con ENI en APP (AZ b)
    lam = vertex("", icon("lambda_function", COMP), 900, 818, 56, 56)
    vertex("Lambda procesar-orden\nENI en subredes APP\nSG-Lambda", text(11, DARK, "right", 1), 730, 822, 162, 50)

    # ALB -> pods 3001-3004
    edge(alb, eks, anchor(alb, .5, 1), (500, 616), via=[(635, 556), (500, 556)])
    edge(alb, eks, anchor(alb, .5, 1), (860, 616), via=[(635, 556), (860, 556)])
    lbl("HTTP 3001-3004", 568, 556, 96, 16, 10)
    lbl("HTTP 3001-3004", 748, 556, 96, 16, 10)
    # NAT -> nodos (descarga de imagenes)
    edge(nat, eks, anchor(nat, .5, 1), (446, 616), style="dashed=1;")
    lbl("HTTPS 443", 446, 526, 66, 16, 10)

    # ------------------------------------------------------------ Capa 3: RDS
    rds_a = vertex("", icon("rds", DBBLUE), 378, 1000, 64, 64)
    rds_b = vertex("", icon("rds", DBBLUE), 828, 1000, 64, 64)
    vertex("RDS MySQL Multi-AZ\nPrimaria · us-east-1a", text(12, DARK, "center", 1), 310, 1068, 200, 34)
    vertex("RDS MySQL Multi-AZ\nStandby · us-east-1b", text(12, DARK, "center", 1), 760, 1068, 200, 34)
    edge(rds_a, rds_b, anchor(rds_a, 1, .5), anchor(rds_b, 0, .5), style="dashed=1;startArrow=block;startFill=1;")
    lbl("Replicación síncrona / failover automático", 635, 1032, 270, 18, 11, 1)

    # pods AZ a -> RDS primaria
    edge(eks, rds_a, (392, 806), (392, 1000))
    lbl("MySQL 3306", 392, 880, 76)
    # pods AZ b -> RDS primaria (entra por 410)
    edge(eks, rds_a, (720, 806), (410, 1000), via=[(720, 934), (410, 934)])
    lbl("MySQL 3306", 565, 934, 76)
    # Lambda -> RDS primaria (entra por 428)
    edge(lam, rds_a, anchor(lam, .5, 1), (428, 1000), via=[(928, 952), (428, 952)])
    lbl("MySQL 3306", 720, 952, 76)

    # ------------------------------------------------------------ VPC Endpoint DynamoDB
    vpce = vertex("", icon("endpoints", NET), 1110, 700, 56, 56)
    vertex("VPC Endpoint Gateway DynamoDB\n(asociado a RT APP)", text(11, DARK, "left", 1), 1100, 760, 270, 34)
    edge(lam, vpce, anchor(lam, 1, .3), anchor(vpce, 0, .5), via=[(1085, 834.8), (1085, 728)])
    lbl("HTTPS 443", 1020, 835, 70, 16, 10)

    # ------------------------------------------------------------ Servicios fuera de la VPC (columna derecha)
    vertex("", box("#FFFFFF", "#9E9E9E", DARK, dashed=1, extra="arcSize=3;"), 1420, 96, 470, 745)
    vertex("Servicios regionales fuera de la VPC (rol LabRole)", text(12, GREY, "center", 1, "middle"), 1430, 808, 450, 24)

    cart = vertex("", icon("lambda_function", COMP), 1445, 150, 56, 56)
    vertex("Lambda\nprocesar-carrito\n(Cart)", text(11, DARK, "left", 1), 1508, 152, 130, 52)
    crt = vertex("", icon("lambda_function", COMP), 1650, 150, 56, 56)
    vertex("Lambda crear-orden\n(Create-Order)", text(11, DARK, "left", 1), 1712, 160, 170, 36)
    ddb = vertex("", icon("dynamodb", DBBLUE), 1445, 320, 56, 56)
    vertex("DynamoDB\ncarrito + ORDER#\nTTL activo", text(11, DARK, "left", 1), 1432, 380, 160, 52)
    sqs = vertex("", icon("sqs", INTEG), 1650, 490, 56, 56)
    vertex("SQS cola de órdenes\nvisibilidad 360 s", text(11, DARK, "left", 1), 1712, 498, 170, 36)
    dlq = vertex("", icon("sqs", INTEG, "opacity=70;"), 1650, 660, 56, 56)
    vertex("SQS DLQ\nmaxReceiveCount 3", text(11, DARK, "left", 1), 1712, 668, 170, 36)
    cw = vertex("", icon("cloudwatch_2", INTEG), 1445, 660, 56, 56)
    vertex("CloudWatch\nLogs + alarma DLQ\n(excepción: sin\nContainer Insights)", text(11, DARK, "left", 1), 1432, 720, 170, 66)

    # API GW -> Lambdas (por arriba)
    edge(apigw, crt, (417, 120), (1678, 150), via=[(417, 84), (1678, 84)])
    edge(apigw, cart, (439, 120), (1473, 150), via=[(439, 106), (1473, 106)])
    lbl("AWS_PROXY  POST/GET /api/orders", 1150, 84, 214)
    lbl("AWS_PROXY  GET/POST/DELETE /api/cart", 1000, 106, 244)
    # Cart -> DynamoDB
    edge(cart, ddb, anchor(cart, .5, 1), anchor(ddb, .5, 0))
    lbl("HTTPS 443", 1473, 263, 66)
    # Create -> DynamoDB / SQS
    edge(crt, ddb, (1661, 206), anchor(ddb, 1, .5), via=[(1661, 348)])
    lbl("HTTPS 443", 1585, 348, 66)
    edge(crt, sqs, (1695, 206), (1695, 490))
    lbl("SendMessage\nHTTPS 443", 1760, 300, 84, 30)
    # SQS -> DLQ
    edge(sqs, dlq, anchor(sqs, .5, 1), anchor(dlq, .5, 0))
    lbl("tras 3 recepciones", 1678, 603, 120, 16, 10)
    # DLQ -> CloudWatch
    edge(dlq, cw, anchor(dlq, 0, .5), anchor(cw, 1, .5), style="dashed=1;")
    lbl("alarma > 0 mensajes", 1583, 688, 118, 16, 10)
    # SQS -> Lambda procesar-orden (ESM)
    edge(sqs, lam, anchor(sqs, 0, .5), (956, 857.2), via=[(1406, 518), (1406, 857.2)])
    lbl("ESM polling (batch 1, concurrencia máx. 2)", 1200, 857, 252)
    # VPC endpoint -> DynamoDB
    edge(vpce, ddb, anchor(vpce, 1, .5), anchor(ddb, 0, .5), via=[(1392, 728), (1392, 348)])
    lbl("HTTPS 443 (endpoint)", 1290, 728, 130, 16, 10)

    # ------------------------------------------------------------ Pie: Security Groups
    sgs = [
        ("SG-ALB", "rojo", "80 desde 0.0.0.0/0 · salida solo 3001-3004 a subredes App"),
        ("SG-EKS", "azul", "3001-3004 desde SG-ALB · salida 443 (ECR/EKS/STS vía NAT) y 3306 a SG-RDS"),
        ("SG-Lambda", "naranja", "sin entrada · salida 3306 a SG-RDS y 443 a prefix list de DynamoDB"),
        ("SG-RDS", "morado", "3306 desde SG-Lambda y SG-EKS · nada desde 0.0.0.0/0"),
    ]
    vertex("Security Groups (SG)", box("#FFFFFF", "#9E9E9E", DARK, fs=14, dashed=1, extra="arcSize=3;"), 20, 1180, 720, 40 + 52 * len(sgs))
    for j, (n, c, r) in enumerate(sgs):
        pal = PAL[c]
        y = 1222 + 52 * j
        vertex("", icon("shield", pal["stroke"]), 40, y + 4, 34, 34)
        vertex(n, text(13, DARK, "left", 1, "middle"), 86, y + 4, 100, 34)
        vertex(r, text(12, DARK, "left", 0, "middle"), 190, y, 540, 42)

    # ------------------------------------------------------------ Pie: flujo
    flujo = [
        ("h", "Síncrono: productos"),
        ("1", "Navegador → S3 Static Website (HTTP 80): carga la SPA"),
        ("2", "Navegador → API Gateway REST /api/products (HTTPS 443)"),
        ("3", "API Gateway → IGW → ALB (HTTP 80 + header X-Origin-Verify)"),
        ("4", "ALB → pod get/create/update/delete-product (TCP 3001-3004)"),
        ("5", "Pod → RDS MySQL primaria (3306); la respuesta vuelve por el mismo camino"),
        ("h", "Carrito y orden asíncrona"),
        ("6", "Carrito: API GW → procesar-carrito (AWS_PROXY) → DynamoDB (HTTPS 443)"),
        ("7", "POST /api/orders → crear-orden: ORDER# estado pendiente en DynamoDB + SendMessage a SQS; responde 202"),
        ("8", "SQS → procesar-orden (ESM): INSERT en RDS (3306), borra carrito y marca ORDER# procesado vía endpoint"),
        ("9", "Si falla: reaparece a los 360 s; tras 3 recepciones va a la DLQ y dispara la alarma de CloudWatch"),
    ]
    colores = ["#1F6FB2", "#3F8F29", "#7D3C98", "#DD344C", "#D86613", "#147EBA"]
    fy0 = 1180
    nh = sum(1 for f in flujo if f[0] == "h")
    vertex("Flujo de la aplicación", box("#FFFFFF", "#9E9E9E", DARK, fs=14, dashed=1, extra="arcSize=3;"), 760, fy0, 880, 56 + 24 * nh + 26 * (len(flujo) - nh))
    y = fy0 + 42
    for n, t in flujo:
        if n == "h":
            vertex(t, text(12, "#1F6FB2", "left", 1, "middle"), 780, y, 400, 22)
            y += 24
        else:
            vertex(n, f"ellipse;whiteSpace=wrap;html=1;fillColor={colores[(int(n) - 1) % 6]};strokeColor=none;"
                   "fontColor=#FFFFFF;fontSize=11;fontStyle=1;align=center;verticalAlign=middle;", 780, y + 1, 22, 22)
            vertex(t, text(12, DARK, "left", 0, "middle"), 812, y, 820, 24)
            y += 26

    vertex("Excepciones del Lab: NAT único (1 NAT/EIP), sin Container Insights, rol LabRole en todos los servicios.\n"
           "Los valores reales (ALB_DNS, RDS_ENDPOINT, QUEUE_URL, API_ID) no se muestran.",
           text(10, GREY, "left", 0), 1660, 1184, 230, 90)

    H = 1560
    return (
        '<mxfile host="app.diagrams.net" agent="gen_cleanmarket" version="24.7.0">\n'
        '  <diagram id="tobe" name="TO-BE CleanMarket">\n'
        '    <mxGraphModel dx="1600" dy="1000" grid="1" gridSize="10" guides="1" tooltips="1" connect="1" arrows="1" fold="1" '
        f'page="1" pageScale="1" pageWidth="{W}" pageHeight="{H}" math="0" shadow="0">\n'
        '      <root>\n        <mxCell id="0"/>\n        <mxCell id="1" parent="0"/>\n'
        + "\n".join("        " + c for c in cells)
        + "\n      </root>\n    </mxGraphModel>\n  </diagram>\n</mxfile>\n"
    )


if __name__ == "__main__":
    out = sys.argv[1]
    xml = build()
    with open(out, "w", encoding="utf-8") as f:
        f.write(xml)
    print(f"OK {out} ({len(cells)} celdas)")
