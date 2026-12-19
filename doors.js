const tape = document.getElementById('tape');
const osd = document.getElementById('osd');
const statusLine = document.getElementById('status');
const doors = [...tape.querySelectorAll('.door')];
const setLocked = (locked) => doors.forEach((d) => { d.disabled = locked; });

function rewind(door) {
  osd.textContent = '◀◀ Перемотка';
  osd.hidden = false;
  statusLine.textContent = `${door.dataset.door} — не та дверь. Посчитай ещё раз.`;
  tape.classList.add('rewind');
  setLocked(true);
  setTimeout(() => {
    osd.hidden = true;
    tape.classList.remove('rewind');
    setLocked(false);
    door.focus({ preventScroll: true });
  }, 1500);
}

function openDoor() {
  setLocked(true);
  const text = document.createElement('span');
  text.textContent = 'Дверь открыта. Осталось 499.';
  const link = document.createElement('a');
  link.className = 'plate';
  link.href = document.querySelector('a.plate').href;
  link.textContent = 'Скачать для Windows';
  osd.replaceChildren(text, link);
  osd.hidden = false;
  statusLine.textContent = 'Верно: 4 + 4 + 0 = 8.';
  link.focus({ preventScroll: true });
}

doors.forEach((door) => door.addEventListener('click', () => (door.dataset.door === '440' ? openDoor() : rewind(door))));
