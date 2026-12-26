"""Create the actor's phone PDFs and the complete plain-text script."""
from pathlib import Path
from os import environ, getuid
from reportlab.pdfgen.canvas import Canvas
from reportlab.lib.colors import HexColor
from reportlab.pdfbase import pdfmetrics as fm
from reportlab.pdfbase.ttfonts import TTFont
from lines import SCENES, MOM, span, filename

ROOT = Path(__file__).resolve().parents[2]
FRAMES = Path(environ.get('DD_FRAMES', f'/tmp/dd-lines-{getuid()}'))
OUT = ROOT / 'output'
(OUT / 'pdf').mkdir(parents=True, exist_ok=True)
for name, file in [('regular', 'Sans-Regular'), ('bold', 'Sans-SemiBold'), ('mono', 'Mono-SemiBold')]:
    fm.registerFont(TTFont(name, str(ROOT / ('game/assets/fonts/IBMPlex' + file + '.ttf'))))
W, H, M = 420, 840, 24
INK, IVORY, DIM, RULE = '#101716', '#F6F4E7', '#C0CBC5', '#36463F'
COLORS = {1: '#82ECBB', 2: '#FFBA75'}
INTRO = [
    'Два голоса на четыре ролика. Говорите друг с другом, как в обычном матче. Реплика стоит в кавычках сразу под номером игрока. Следующая строка подскажет, как её сыграть. Чих, крик и смех сыграйте сами.',
    'Запишите по одному MP3 на человека в порядке сцен. Можно прислать отдельные файлы. Между репликами оставляйте 1–2 секунды тишины. Если удобно, сделайте два дубля каждой фразы, второй чуть свободнее.',
    'Ориентируйтесь на длительность фраз. Подгонять запись под секунды не нужно. Таймер начинается заново в каждой сцене. Слушайте игру в наушниках, чтобы она не попала в запись.',
    'Пишите без музыки, эха и фильтров. На громких звуках чуть отвернитесь от микрофона. Сохраните вдохи, паузы и окончания фраз. Титры, название игры и призывы в конце не озвучивайте.',
]


def save_text():
    txt = ['DEAD DECIBEL  /  ТЕКСТ ДЛЯ ЗАПИСИ', *INTRO,
           'Видео для репетиции. Когда появится «ГОВОРИ», произнеси верхнюю реплику. Внизу уже видна следующая. Время начала отсчёта в видео для каждой сцены указано ниже.\n00:00   Шкаф\n00:18   У шлюза\n00:36   Профи\n00:53   Точка доступа',
           'Игрок 1  /  DD_P1.mp3\nИгрок 2  /  DD_P2.mp3']
    for i, sc in enumerate(SCENES, 1):
        txt += ['─' * 34, f'{i:02d}   {sc.title.upper()}    /    {sc.length} с', sc.context]
        for q in sc.cues:
            if i == 1 and q.start == 10:
                txt.append('С 9,5 до 10,0 с оба молчат.')
            txt.append(f'ИГРОК {q.role}    {span(q)}    /    {q.mood}\n«{q.text}»\n{q.direction}')
        if i == 1:
            txt += ['Запиши крик с запасом. На монтаже он оборвётся на пике.',
                    f'ВАРИАНТ ВМЕСТО ЧИХА    {span(MOM)}    /    DD_Mama.mp3\n«{MOM.text}»\n{MOM.direction}']
        if i == 2:
            txt += ['«Эй» звучит, когда друг отворачивается. Шлюз ещё закрыт. В конце оставляем выбор за кадром.']
        if i == 3:
            txt += ['Третий игрок молчит. Хруст стекла и звон бутылки уже есть в игре.']
    (OUT / 'Dead-Decibel-Text.txt').write_text('\n\n'.join(txt) + '\n', encoding='utf-8')


def wrap(line, size, font, width=W - 2*M):
    out = ['']
    for word in line.split():
        if fm.stringWidth((out[-1] + ' ' + word).strip(), font, size) > width:
            out.append('')
        out[-1] = (out[-1] + ' ' + word).strip()
    if len(out) > 1 and len(out[-1]) < 8 and len(out[-2].split()) > 1:
        rest, last = out[-2].rsplit(' ', 1)
        if fm.stringWidth(last + ' ' + out[-1], font, size) < width:
            out[-2], out[-1] = rest, last + ' ' + out[-1]
    return out


def role_pdf(role):
    pdf = Canvas(str(OUT / 'pdf' / f'Dead-Decibel-P{role}.pdf'), pagesize=(W,H), pageCompression=1)
    pdf.setTitle(f'Dead Decibel  /  Игрок {role}  /  Четыре сцены')
    pdf.setAuthor('Dead Decibel')
    accent = COLORS[role]

    def write(txt, y, size=14, font='regular', color=IVORY, x=M, right=False):
        pdf.setFont(font, size)
        pdf.setFillColor(HexColor(color))
        width = fm.stringWidth(txt, font, size)
        assert width <= (x-M if right else W-M-x)+0.01, txt
        pdf.drawString(x-width if right else x, H-y, txt)

    def para(txt, y, size, leading, font='regular', color=DIM):
        for row in wrap(txt, size, font):
            write(row, y, size, font, color)
            y += leading
        return y

    def rule(y):
        pdf.setStrokeColor(HexColor(RULE))
        pdf.setLineWidth(0.65)
        pdf.line(M,H-y,W-M,H-y)

    for no, sc in enumerate(SCENES, 1):
        pdf.bookmarkPage(f'p{no}')
        pdf.addOutlineEntry(f'{no}. {sc.title}', f'p{no}')
        pdf.setFillColor(HexColor(INK))
        pdf.rect(0,0,W,H,stroke=0,fill=1)
        write('DEAD DECIBEL', 30, 12, 'mono', DIM)
        write(f'ИГРОК {role}   /   {no} ИЗ 4', 30, 12, 'mono', accent, W-M, True)
        rule(44)
        write(sc.title, 84, 33, 'bold')
        write(f'{sc.length} СЕК', 83, 13, 'mono', DIM, W-M, True)
        lines = [q for q in sc.cues if q.role == role]
        busy = len(lines) > 2
        img_w = (W if len(lines) == 1 else 342) if not busy else 320
        img_h = img_w * 9/16
        pdf.drawImage(str(FRAMES / f'{no}-{sc.photo:04d}.jpg'), (W-img_w)/2, H - 104 - img_h, img_w, img_h)
        y = 104 + img_h
        if not busy:
            y = para(sc.context, y+24, 14.4, 18.2) + 3
        y += 10
        for q in lines:
            rule(y)
            write(span(q), y+21, 13.1, 'mono', accent)
            write(q.mood.upper(), y+21, 12.1, 'mono', accent, W-M, True)
            big = 21.0 if busy else 24 if len(lines) == 2 else 27
            y = para(q.text, y + 25 + big, big, big*1.12, 'bold', IVORY)
            y = para(q.direction, y-2, 13.7 if busy else 14.7, 17.4 if busy else 18.5)
            y += 4 if busy else 12
        if not busy or y < 681:
            rule(y)
            y = para(sc.notes[role-1], y+23, 14, 17.5, 'regular', DIM)
        print('Layout', role, no, round(y))
        assert y <= 759
        rule(759)
        write(filename(role), 782, 13, 'mono', accent)
        write('ОДИН ФАЙЛ НА ВСЕ СЦЕНЫ',782,11.6,'mono',DIM,W-M,True)
        para('Читай только крупные реплики. Оставляй 1–2 секунды между ними. Запиши чистый голос без музыки и эффектов.', 805, 12.7, 16)
        pdf.showPage()
    pdf.save()


if __name__ == '__main__':
    save_text()
    for r in (1,2):
        role_pdf(r)
