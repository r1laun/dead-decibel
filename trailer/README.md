# Dead Decibel · Stay Quiet

Готовые файлы — Dead-Decibel-Trailer.mp4 и Dead-Decibel-Cover.jpg.

Сцены поставлены в Godot 4.7.2 с моделями, локациями и звуками игры. Монтажные индикаторы шума и нагрева добавлены при обработке. Английские голоса синтезированы eSpeak NG. Музыка генерируется в mix.py.

Для повторной сборки на macOS запускайте из корня проекта. Нужны Godot, FFmpeg с libx264, Python 3 с Pillow, NumPy, SciPy и espeakng-loader. Скрипты используют /tmp/ddmovie для промежуточных кадров. Запускайте по очереди. Экспорт заменяет предыдущие файлы.

```sh
bash trailer/shoot.sh full
bash trailer/shoot.sh full cover
python3 trailer/mix.py
python3 trailer/cover.py
bash trailer/export.sh
```
