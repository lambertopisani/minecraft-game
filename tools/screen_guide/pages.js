// Every page of the guide: where each number goes on the 1280 x 720 picture, and
// what it says in each language. Numbers follow the order of the list. A point
// without a place becomes a yellow note.
module.exports = [
  {
    id: 'start',
    title: { en: 'The first start: type your name', es: 'La primera vez: escribe tu nombre' },
    points: [
      [345, 128, { en: '<b>Your name.</b> Type it on the keyboard or click the letters.', es: '<b>Tu nombre.</b> Escríbelo con el teclado o haz clic en las letras.' }],
      [912, 135, { en: '<b>Green tick.</b> Go on. Next you pick a face.', es: '<b>Botón verde.</b> Seguir. Después eliges una cara.' }],
      [1150, 234, { en: '<b>Speaker.</b> Says again what the page asks.', es: '<b>Altavoz.</b> Repite lo que pregunta la página.' }],
      [200, 634, { en: '<b>Link PC (grown-ups).</b> Brings the players from another PC, so nobody has to be added twice.', es: '<b>Vincular PC (adultos).</b> Trae los jugadores de otro PC, para no añadir a nadie dos veces.' }],
      [1080, 634, { en: '<b>Language.</b> Changes between Spanish and English, on this PC.', es: '<b>Idioma.</b> Cambia entre español e inglés, en este PC.' }],
      [1150, 146, { en: '<b>Red cross.</b> Closes this page without adding a player.', es: '<b>Cruz roja.</b> Cierra esta página sin añadir un jugador.' }],
    ],
  },
  {
    id: 'players',
    title: { en: 'Who is playing?', es: '¿Quién va a jugar?' },
    points: [
      [276, 280, { en: '<b>Click your picture</b> to play. The yellow one played last.', es: '<b>Haz clic en tu dibujo</b> para jugar. El amarillo es quien jugó la última vez.' }],
      [594, 112, { en: '<b>Pencil.</b> Change the name, the face or the photo, or remove the player (see the next page).', es: '<b>Lápiz.</b> Cambia el nombre, la cara o la foto, o quita al jugador (mira la página siguiente).' }],
      [712, 280, { en: '<b>Green plus.</b> Add a new player.', es: '<b>Más verde.</b> Añadir un jugador nuevo.' }],
      [1150, 234, { en: '<b>Speaker.</b> Says the question again.', es: '<b>Altavoz.</b> Repite la pregunta.' }],
      [1000, 482, { en: '<b>Link PC (grown-ups).</b> Link this PC with another one and bring its players here.', es: '<b>Vincular PC (adultos).</b> Vincula este PC con otro y trae aquí sus jugadores.' }],
      [1000, 576, { en: '<b>Language.</b> Spanish or English.', es: '<b>Idioma.</b> Español o inglés.' }],
      [1150, 146, { en: '<b>Red cross.</b> Closes this page.', es: '<b>Cruz roja.</b> Cierra esta página.' }],
    ],
  },
  {
    id: 'edit',
    title: { en: 'Change or remove a player', es: 'Cambiar o quitar un jugador' },
    points: [
      [345, 128, { en: '<b>The name.</b> Type a new one.', es: '<b>El nombre.</b> Escribe uno nuevo.' }],
      [912, 135, { en: '<b>Green tick.</b> Goes on to the faces. There, the camera adds a photo and the lock opens the settings (both need the PIN).', es: '<b>Botón verde.</b> Sigue a las caras. Allí, la cámara añade una foto y el candado abre los ajustes (los dos piden el PIN).' }],
      [262, 520, { en: '<b>Bin (grown-ups).</b> Removes the player, after the PIN and one more question. Also from linked PCs, the next time they meet. Their islands stay.', es: '<b>Papelera (adultos).</b> Quita al jugador, tras el PIN y una pregunta más. También de los PC vinculados, la próxima vez que se encuentren. Sus islas se quedan.' }],
      [1150, 146, { en: '<b>Red cross.</b> Closes this page and changes nothing.', es: '<b>Cruz roja.</b> Cierra esta página sin cambiar nada.' }],
    ],
  },
  {
    id: 'islands',
    title: { en: 'Pick an island', es: 'Elige una isla' },
    points: [
      [500, 96, { en: '<b>Back.</b> Your face with the arrow goes to "who is playing".', es: '<b>Volver.</b> Tu cara con la flecha lleva a "quién va a jugar".' }],
      [199, 354, { en: '<b>Islands on this PC,</b> up to six. Click one to play. Below is who made it. Yellow is the last one you played.', es: '<b>Islas de este PC,</b> hasta seis. Haz clic en una para jugar. Debajo está quién la hizo. La amarilla es la última en la que jugaste.' }],
      [530, 630, { en: '<b>Green plus.</b> Make a new island. With six already, it asks which one should go.', es: '<b>Más verde.</b> Hacer una isla nueva. Si ya hay seis, pregunta cuál se va.' }],
      [190, 630, { en: '<b>Red power button.</b> Saves the island and closes the game.', es: '<b>Botón rojo de apagar.</b> Guarda la isla y cierra el juego.' }],
      [1050, 254, { en: '<b>Islands open on other PCs.</b> Click one to visit. The small figures show how many are playing there.', es: '<b>Islas abiertas en otros PC.</b> Haz clic en una para visitarla. Las figuras pequeñas muestran cuántos juegan allí.' }],
      [1078, 156, { en: '<b>Speaker.</b> Says again what the page asks.', es: '<b>Altavoz.</b> Repite lo que pregunta la página.' }],
      [1174, 156, { en: '<b>Red cross.</b> Back to the game. Not shown when no island is open yet.', es: '<b>Cruz roja.</b> Volver al juego. No aparece si aún no hay ninguna isla abierta.' }],
    ],
  },
  {
    id: 'game',
    title: { en: 'The game screen', es: 'La pantalla del juego' },
    points: [
      [60, 106, { en: '<b>Islands.</b> Opens the page with all your islands: change island, make a new one, or stop playing.', es: '<b>Islas.</b> Abre la página con todas tus islas: cambiar de isla, hacer una nueva o dejar de jugar.' }],
      [162, 106, { en: "<b>Undo.</b> Takes back your own last change, never someone else's. Also Ctrl+Z.", es: '<b>Deshacer.</b> Quita tu último cambio, nunca el de otra persona. También Ctrl+Z.' }],
      [300, 106, { en: '<b>Help.</b> Shows a picture of all the keys. Also H.', es: '<b>Ayuda.</b> Muestra un dibujo con todas las teclas. También H.' }],
      [446, 106, { en: '<b>Friends button.</b> Opens the window to visit another island or open yours. Also P. This picture never changes.', es: '<b>Botón de amigos.</b> Abre la ventana para visitar otra isla o abrir la tuya. También P. Este dibujo no cambia nunca.' }],
      [262, 155, { en: '<b>Speed.</b> Hidden until you press F3. The fps number should stay at 30 or more.', es: '<b>Velocidad.</b> Oculta hasta que pulsas F3. El número de fps debe ser 30 o más.' }],
      [985, 54, { en: '<b>Who is playing.</b> One figure and name per player. <b>The white card is you;</b> click it to change player or name. Red is always the host. Faded means the connection is lost.', es: '<b>Quién juega.</b> Una figura y un nombre por jugador. <b>La tarjeta blanca eres tú;</b> haz clic en ella para cambiar de jugador o de nombre. El rojo es siempre el anfitrión. Si se ve tenue, se perdió la conexión.' }],
      [1130, 385, { en: '<b>Send a picture:</b> hello, love, come here, look, well done. It pops up above your head for the others. Only shown while playing together.', es: '<b>Enviar un dibujo:</b> hola, cariño, ven, mira, muy bien. Los demás lo ven sobre tu cabeza. Solo aparece al jugar juntos.' }],
      [455, 300, { en: '<b>Another player.</b> The name and heart show through hills, so nobody gets lost. You never see your own figure, because you look through its eyes.', es: '<b>Otro jugador.</b> El nombre y el corazón se ven a través de las montañas, para que nadie se pierda. Nunca ves tu propia figura, porque miras con sus ojos.' }],
      [1050, 430, { en: '<b>Animals.</b> Point at one: the dot becomes a heart. Click to pet it, and it follows you for a while. It stays to live where you take it.', es: '<b>Animales.</b> Apunta a uno: el punto se vuelve un corazón. Haz clic para acariciarlo y te sigue un rato. Se queda a vivir donde lo lleves.' }],
      [640, 392, { en: '<b>Aiming dot.</b> Left click adds a block where you aim, right click takes one away.', es: '<b>Punto de mira.</b> El clic izquierdo pone un bloque donde apuntas y el derecho lo quita.' }],
      [118, 618, { en: '<b>Kinds of blocks.</b> The tree shows nature and building blocks, the paint shows colours. Also the 0 key.', es: '<b>Tipos de bloques.</b> El árbol muestra naturaleza y construcción, y la pintura muestra colores. También la tecla 0.' }],
      [700, 618, { en: '<b>Blocks.</b> The yellow frame is the block you will place. Change it with keys 1 to 9 or the mouse wheel.', es: '<b>Bloques.</b> El marco amarillo es el bloque que vas a poner. Cámbialo con las teclas 1 a 9 o la rueda del ratón.' }],
      [null, null, { en: '<b>To click a button,</b> press Esc first to get the mouse pointer back. Click the island to go on playing.', es: '<b>Para hacer clic en un botón,</b> pulsa antes Esc y volverá la flecha del ratón. Haz clic en la isla para seguir jugando.' }],
      [null, null, { en: '<b>Day and night.</b> One day takes 16 minutes, 5 of them night. The animals sleep then, and you can go on building.', es: '<b>Día y noche.</b> Un día dura 16 minutos, 5 de ellos de noche. Los animales duermen y tú puedes seguir construyendo.' }],
    ],
    extra: { en: 'F3: speed shows here', es: 'F3: aquí sale la velocidad' },
  },
  {
    id: 'friends',
    title: { en: 'Play together (P key)', es: 'Jugar juntos (tecla P)' },
    points: [
      [420, 150, { en: "<b>This PC's badge.</b> It looks the same on every PC, so friends know which island is yours.", es: '<b>El dibujo de este PC.</b> Es igual en todos los PC, para que los amigos sepan cuál es tu isla.' }],
      [440, 345, { en: '<b>Door.</b> Green and open: friends can visit your island. Click it to open or close.', es: '<b>Puerta.</b> Verde y abierta: los amigos pueden visitar tu isla. Haz clic para abrir o cerrar.' }],
      [625, 428, { en: '<b>An open island.</b> Click it to visit. The small figures show how many are playing.', es: '<b>Una isla abierta.</b> Haz clic para visitarla. Las figuras pequeñas muestran cuántos juegan.' }],
      [819, 428, { en: '<b>With a lock:</b> not linked yet. A grown-up clicks it and types the code from that PC, only once.', es: '<b>Con candado:</b> aún sin vincular. Un adulto hace clic y escribe el código de ese PC, una sola vez.' }],
      [1094, 512, { en: '<b>Grown-ups.</b> Asks for the PIN and shows the code for another PC.', es: '<b>Adultos.</b> Pide el PIN y muestra el código para otro PC.' }],
      [1150, 146, { en: '<b>Red cross.</b> Back to the game.', es: '<b>Cruz roja.</b> Volver al juego.' }],
    ],
  },
  {
    id: 'link',
    title: { en: 'Grown-ups: link a new PC', es: 'Adultos: vincular un PC nuevo' },
    points: [
      [356, 300, { en: '<b>The other PC.</b> Click its badge and type the code that it shows. Its players and photos then appear here.', es: '<b>El otro PC.</b> Haz clic en su dibujo y escribe el código que muestra. Sus jugadores y fotos aparecen aquí.' }],
      [320, 630, { en: '<b>Only if no badge appears:</b> type the address that the other PC shows, then click the button next to it.', es: '<b>Solo si no sale ningún dibujo:</b> escribe la dirección que muestra el otro PC y haz clic en el botón de al lado.' }],
      [1150, 146, { en: '<b>Red cross.</b> Back without linking.', es: '<b>Cruz roja.</b> Volver sin vincular.' }],
      [null, null, { en: 'The other PC must have an island open and show its code (see the next page).', es: 'El otro PC debe tener una isla abierta y mostrar su código (mira la página siguiente).' }],
    ],
  },
  {
    id: 'code',
    title: { en: 'Grown-ups: the code for another PC', es: 'Adultos: el código para otro PC' },
    points: [
      [170, 196, { en: "<b>This PC's badge.</b> Look for it on the other PC.", es: '<b>El dibujo de este PC.</b> Búscalo en el otro PC.' }],
      [620, 318, { en: '<b>The code.</b> Type it on the other PC. It works for one PC and two minutes, while this page is open.', es: '<b>El código.</b> Escríbelo en el otro PC. Sirve para un PC y dos minutos, con esta página abierta.' }],
      [1005, 380, { en: '<b>New code.</b> When the time is up.', es: '<b>Código nuevo.</b> Cuando se acaba el tiempo.' }],
      [320, 630, { en: '<b>Address.</b> Only needed when the other PC does not find this one. You type it there, not here.', es: '<b>Dirección.</b> Solo hace falta si el otro PC no encuentra este. Se escribe allí, no aquí.' }],
    ],
  },
  {
    id: 'settings',
    title: { en: 'Grown-ups: settings of a player', es: 'Adultos: ajustes de un jugador' },
    points: [
      [160, 256, { en: '<b>Younger child.</b> The game also says the name of each block.', es: '<b>Más pequeño.</b> El juego también dice el nombre de cada bloque.' }],
      [160, 350, { en: '<b>Older child.</b> The game only says what each page asks.', es: '<b>Más grande.</b> El juego solo dice lo que pregunta cada página.' }],
      [160, 444, { en: '<b>Voice.</b> On or off, for everybody on this PC.', es: '<b>Voz.</b> Encendida o apagada, para todos en este PC.' }],
      [160, 560, { en: '<b>Remove player.</b> Takes the player off the list, also on linked PCs. Their islands stay.', es: '<b>Quitar jugador.</b> Quita al jugador de la lista, también en los PC vinculados. Sus islas se quedan.' }],
      [null, null, { en: 'To get here: pencil on the player, green tick, lock, PIN.', es: 'Para llegar aquí: lápiz del jugador, botón verde, candado, PIN.' }],
    ],
  },
];
