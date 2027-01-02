class_name Words
extends RefCounted
## Every word the game shows or says, in Spanish and in English.
##
## The code uses the English text: Words.t("Pick an island!"). To add or change a
## translation, edit the list below; a test finds texts that are missing here.
## To add a language, add its list and its name.

const NAMES := {"es": "Español", "en": "English"}

static var language := "es"
## Sentences from elsewhere: those of the challenges, English -> Spanish.
static var extra := {}

const SPANISH := {
	"Phone page":
		"Página del móvil",
	"The phone page on your NAS shows today's minutes of each child, also when this PC is off.":
		"La página del móvil, en tu NAS, muestra los minutos de hoy de cada niño, también con este PC apagado.",
	"1.  Open the phone page on your phone. The first time, it shows an address and a code.\n2.  Type the address here, then the code:":
		"1.  Abre la página en tu móvil. La primera vez muestra una dirección y un código.\n2.  Escribe aquí la dirección y luego el código:",
	"Next":
		"Siguiente",
	"Type the code from the phone page":
		"Escribe el código de la página del móvil",
	"That does not look like an address. It is like 192.168.1.20:24685.":
		"Eso no parece una dirección. Es como 192.168.1.20:24685.",
	"That code does not work. Look at the phone page again.":
		"Ese código no sirve. Mira otra vez la página del móvil.",
	"The NAS does not answer. Check the address, and that the phone page is running on the NAS.":
		"El NAS no responde. Revisa la dirección, y que la página del móvil esté en marcha en el NAS.",
	"Linked! The linked PCs get it from here by themselves.":
		"¡Vinculado! Los PC vinculados lo reciben de aquí solos.",
	"Linked with %s":
		"Vinculado con %s",
	"This PC is looking for the NAS...":
		"Este PC está buscando el NAS...",
	"It works. The NAS answered at %s.":
		"Funciona. El NAS respondió a las %s.",
	"The NAS does not answer now. The game goes on as always, and this PC keeps trying.":
		"El NAS no responde ahora. El juego sigue como siempre, y este PC lo sigue intentando.",
	"The NAS does not know this PC any more. Link it again with a new code.":
		"El NAS ya no conoce este PC. Vincúlalo otra vez con un código nuevo.",
	"Every PC reports the minutes while the game is open. The linked PCs know the address too, as soon as they meet.":
		"Cada PC informa de los minutos mientras el juego está abierto. Los PC vinculados también reciben la dirección, en cuanto se encuentran.",
	"Link again":
		"Vincular otra vez",
	"Stop the phone page":
		"Dejar la página del móvil",
	"%s is on the list twice. See Grown-ups, Settings of the game.":
		"%s está dos veces en la lista. Mira en Adultos, Ajustes del juego.",
	"%s is on the list twice, each with their own minutes and limit. Is it the same child?":
		"%s está dos veces en la lista, cada vez con sus minutos y su límite. ¿Es el mismo niño?",
	"Make it one":
		"Unir en uno",
	"Make one player of these two?":
		"¿Unir estos dos jugadores en uno?",
	"Points and today's minutes are added up, and the lower limit stays. Also on the linked PCs, when they next meet. This cannot be undone.":
		"Se suman los puntos y los minutos de hoy, y queda el límite más bajo. También en los PC vinculados, cuando se encuentren. No se puede deshacer.",
	"Keep both":
		"Dejar los dos",
	"%s is already on the list. Is it you?":
		"%s ya está en la lista. ¿Eres tú?",
	"No, I am somebody else":
		"No, soy otra persona",
	"Do you already play on another PC? Link this PC first. Then you are on the list.":
		"¿Ya juegas en otro PC? Vincula primero este PC. Así ya estarás en la lista.",
	"Version %d":
		"Versión %d",
	"Versions of the game":
		"Versiones del juego",
	"Version %d arrived, but Windows or the antivirus did not let it install. Run the installer on this PC yourself.":
		"La versión %d llegó, pero Windows o el antivirus no dejaron instalarla. Ejecuta tú el instalador en este PC.",
	"Version %d is here. It will be installed the next time the game starts on this PC.":
		"La versión %d ya está aquí. Se instalará la próxima vez que se abra el juego en este PC.",
	"A newer version is arriving: %d%%":
		"Está llegando una versión más nueva: %d%%",
	"This game was not put here by its installer, so it cannot give its version to other PCs.":
		"Este juego no se puso con el instalador, así que no puede dar su versión a otros PC.",
	"Linked PCs with an older version get this one by themselves while the game is open on both. They install it the next time the game starts there. The islands stay as they are.":
		"Los PC vinculados con una versión anterior reciben esta solos mientras el juego está abierto en los dos. La instalan la próxima vez que se abra el juego allí. Las islas se quedan como están.",
	"Shall the linked PCs get version %d too? They fetch it from this PC and install it the next time the game starts there. The islands stay as they are.":
		"¿Quieres que los PC vinculados tengan también la versión %d? La copian de este PC y la instalan la próxima vez que se abra el juego allí. Las islas se quedan como están.",
	"Give it to the other PCs":
		"Dársela a los otros PC",
	"Done. The other PCs can get it now.":
		"Listo. Los otros PC ya pueden recibirla.",
	"Game not open, or not installed yet":
		"Juego cerrado, o aún sin instalar",
	"%d at the next start":
		"La %d, al abrir otra vez",
	"%d did not install":
		"La %d no se instaló",
	"This PC has a new version. Click Grown-ups to give it to the other PCs.":
		"Este PC tiene una versión nueva. Pulsa Adultos para dársela a los otros PC.",
	"Building your island...":
		"Preparando tu isla...",
	"Opening your island...":
		"Abriendo tu isla...",
	"Visiting your friend's island...":
		"De visita en la otra isla...",
	"What will your new island be like?":
		"¿Cómo va a ser tu nueva isla?",
	"Let's make a green island!":
		"¡Vamos a hacer una isla verde!",
	"Let's make a beach island!":
		"¡Vamos a hacer una isla con playas!",
	"Let's make a snow island!":
		"¡Vamos a hacer una isla con nieve!",
	"Let's make a desert island!":
		"¡Vamos a hacer una isla con desierto!",
	"Let's make a race track island!":
		"¡Vamos a hacer una isla con pista de carreras!",
	"Let's make an island just for building!":
		"¡Vamos a hacer una isla solo para construir!",
	# The landscapes ("Snow" is also a block)
	"Meadow": "El prado",
	"Beach": "La playa",
	"Desert": "El desierto",
	"Race track": "La pista de carreras",
	"Just building": "Solo construir",
	"The island could not be moved to the recycle bin. Nothing was deleted.":
		"No se pudo mover la isla a la papelera. No se borró nada.",
	"Choose a photo":
		"Elegir una foto",
	"The game cannot open this file. Save the photo as JPG or PNG first.":
		"El juego no puede abrir este archivo. Guarda antes la foto como JPG o PNG.",
	"The photo could not be saved.":
		"No se pudo guardar la foto.",
	"The game is already open in another window on this PC.":
		"El juego ya está abierto en otra ventana de este PC.",
	"PIN saved. You need it to let another PC in or add a photo.":
		"PIN guardado. Hace falta para dejar entrar a otro PC o añadir una foto.",
	"Too many tries. Wait half a minute.":
		"Demasiados intentos. Espera medio minuto.",
	"That is not the PIN.":
		"Ese no es el PIN.",
	"That is not a home network address. It looks like 192.168.1.20.":
		"Esa no es una dirección de la red de casa. Se parece a 192.168.1.20.",
	"The other island closed. You are home again.":
		"La otra isla se cerró. Ya estás en casa.",
	"The other PC did not come back. You are home again.":
		"El otro PC no volvió. Ya estás en casa.",
	"Could not reach the other PC.":
		"No se pudo conectar con el otro PC.",
	"That island is full: five players are there.":
		"Esa isla está llena: ya hay cinco jugadores.",
	"The two PCs have different versions of the game. Update the older one.":
		"Los dos PC tienen versiones distintas del juego. Actualiza el más antiguo.",
	"That code was not right.":
		"Ese código no es correcto.",
	"Link\nPC":
		"Vincular\nPC",
	"Link this PC with another one":
		"Vincular este PC con otro",
	"No badge? Type the address that the other PC shows under its code:":
		"¿No sale el dibujo? Escribe la dirección que el otro PC muestra bajo su código:",
	"~ flying ~":
		"~ volando ~",
	"Undo (Ctrl+Z)":
		"Deshacer (Ctrl+Z)",
	"Islands":
		"Islas",
	"Play together (P)":
		"Jugar juntos (P)",
	"Challenges (R)":
		"Retos (R)",
	"What shall we do? Pick a picture!":
		"¿Qué hacemos? ¡Elige un dibujo!",
	"Collect things to build with (T)":
		"Juntar cosas para construir (T)",
	"Fill your basket! Pick flowers, chop trees and dig for stone.":
		"¡Llena tu canasta! Recoge flores, corta árboles y busca piedras.",
	"Drive with the arrow keys! The long key stops the car and lets you out.":
		"¡Maneja con las flechas! La tecla larga frena el coche y te deja salir.",
	"Ready? When the lights turn green, go!": "¿Listos? ¡Arranca cuando las luces se pongan verdes!",
	"You won the race!": "¡Ganaste la carrera!",
	"You reached the finish! Well done!": "¡Llegaste a la meta! ¡Muy bien!",
	"Everybody made it! Hooray!": "¡Todos llegaron! ¡Hurra!",
	"Race for fun (1)": "Carrera por diversión (1)",
	"Race with a winner (2)": "Carrera con ganador (2)",
	"You drove a whole lap!": "¡Diste una vuelta entera!",
	"Get out of the car (Space)": "Salir del coche (Espacio)",
	"Now you have all the blocks!":
		"¡Ahora tienes todos los bloques!",
	"Those are used up. Go and find more!":
		"Esos ya se acabaron. ¡Ve a buscar más!",
	"Pictures to paint!":
		"¡Dibujos para pintar!",
	"Models to build!":
		"¡Modelos para construir!",
	"Animals, numbers and robot puzzles!":
		"¡Animales, números y retos con el robot!",
	"This one needs two players.":
		"Para este hacen falta dos jugadores.",
	"Shall we keep your picture on the island?":
		"¿Dejamos tu dibujo en la isla?",
	"You did it!":
		"¡Muy bien, lo lograste!",
	"Tell the robot what to do!":
		"¡Dile al robot qué hacer!",
	"Almost! Change a card and try again.":
		"¡Casi! Cambia una tarjeta y prueba otra vez.",
	"Pick an island!":
		"¡Elige una isla!",
	"Which island should go away to make room?":
		"¿Qué isla quitamos para hacer sitio?",
	"Hold the green button to let this island go.":
		"Mantén pulsado el botón verde para quitar esta isla.",
	"Your friends are still here. Do you want to stop playing together?":
		"Todavía hay amigos aquí. ¿Quieres dejar de jugar juntos?",
	"Grown-ups":
		"Adultos",
	"Grown-ups: choose a 4-digit PIN":
		"Adultos: elige un PIN de 4 números",
	"Grown-ups: type your PIN":
		"Adultos: escribe tu PIN",
	"Grown-ups: type the code from the other PC":
		"Adultos: escribe el código del otro PC",
	"Who is playing?":
		"¿Quién va a jugar?",
	"Pick a face!":
		"¡Elige una cara!",
	"Grown-ups: add a photo":
		"Adultos: añadir una foto",
	"Choose a photo...":
		"Elegir una foto...",
	"Turn":
		"Girar",
	"Drag the photo so the face fills the circle.\nIt stays on this PC and the PCs you paired.":
		"Mueve la foto hasta que la cara llene el círculo.\nSolo se guarda en este PC y en los que emparejaste.",
	"Remove photo":
		"Quitar foto",
	"Grown-ups: %s":
		"Adultos: %s",
	"Younger child":
		"Más pequeño",
	"The game also says the name of each block aloud.":
		"El juego también dice en voz alta el nombre de cada bloque.",
	"Older child":
		"Más grande",
	"The game only says what each page asks.":
		"El juego solo dice lo que pregunta cada página.",
	"Free colours":
		"Colores libres",
	"In models and paintings, any colour is right.":
		"En los modelos y los dibujos vale cualquier color.",
	"Follow the leader":
		"Seguir al líder",
	"In models and paintings, the child copies the colours that are shown.":
		"En los modelos y los dibujos hay que copiar los colores que se ven.",
	"Voice: on":
		"Voz: sí",
	"Voice: off":
		"Voz: no",
	"For everybody on this PC.":
		"Para todos en este PC.",
	"The voice is off. To switch it on: pencil, green tick, lock.":
		"La voz está apagada. Para encenderla: lápiz, botón verde, candado.",
	"Remove player":
		"Quitar jugador",
	"Also from the PCs you paired. Islands this player made stay.":
		"También de los PC emparejados. Sus islas se quedan.",
	"Remove %s from the list of players?":
		"¿Quitar a %s de la lista de jugadores?",
	"Keep":
		"Dejar",
	"Remove":
		"Quitar",
	"Type your name!":
		"¡Escribe tu nombre!",
	"New code":
		"Código nuevo",
	"(not on a network)":
		"(sin conexión a una red)",
	"Look there too":
		"Buscar ahí también",
	"Works for one PC, for %d more seconds":
		"Sirve para un PC, durante %d segundos más",
	"This code has ended. Click New code.":
		"Este código ya no sirve. Haz clic en Código nuevo.",
	# Pages for managing PCs
	"Manage another PC":
		"Manejar otro PC",
	"Pause play, copy islands and more, on a child's PC.":
		"Pausar el juego, copiar islas y más, en el PC de un niño.",
	"Let a parent's PC manage this one":
		"Dejar que el PC de los padres maneje este",
	"Shows a code. Do this once, on the child's PC.":
		"Muestra un código. Se hace una sola vez, en el PC del niño.",
	"This PC":
		"Este PC",
	"Remove linked PCs, bring back deleted islands, and put points back to zero.":
		"Quitar PC vinculados, recuperar islas borradas y poner los puntos a cero.",
	# Points
	"Points": "Puntos",
	"Points and cups": "Puntos y copas",
	"Your points and your cups!": "¡Tus puntos y tus copas!",
	"You won a cup!": "¡Ganaste una copa!",
	"Nobody has played on that PC yet.": "Todavía no ha jugado nadie en ese PC.",
	"Back to zero": "Poner a cero",
	"Everybody back to zero": "Poner a todos a cero",
	"For a new start, for example every month. First it shows who, and then asks for the PIN.":
		"Para empezar de nuevo, por ejemplo cada mes. Primero muestra a quién y después pide el PIN.",
	"Put the points of %s back to zero?": "¿Poner a cero los puntos de %s?",
	"Put everybody's points back to zero?": "¿Poner a cero los puntos de todos?",
	"Points, cups and stars start again, also on the linked PCs when they next meet. This cannot be undone.":
		"Los puntos, las copas y las estrellas empiezan de nuevo, también en los PC vinculados cuando se encuentren. No se puede deshacer.",
	"Back to zero. A new start!": "A cero. ¡A empezar de nuevo!",
	"1.  On the parent's PC, click Grown-ups, then Manage another PC, then this badge.\n2.  Type this code there:":
		"1.  En el PC de los padres, haz clic en Adultos, luego en Manejar otro PC y luego en este dibujo.\n2.  Escribe allí este código:",
	"That PC can then pause play, copy islands, bring back deleted ones, and link or remove PCs. Each time it asks for the PIN of this PC.":
		"Ese PC podrá pausar el juego, copiar islas, recuperar las borradas y vincular o quitar PC. Cada vez pide el PIN de este PC.",
	"No badge there? Type this PC's address: %s":
		"¿No sale el dibujo allí? Escribe la dirección de este PC: %s",
	"Linked! That PC can now manage this one.":
		"¡Vinculado! Ese PC ya puede manejar este.",
	"Which PC do you want to manage?":
		"¿Qué PC quieres manejar?",
	"New":
		"Nuevo",
	"Ready":
		"Listo",
	"Not found":
		"No aparece",
	"The game must be running there. The first time, open this on the child's PC: Grown-ups, then Let a parent's PC manage this one.":
		"El juego debe estar abierto allí. La primera vez, abre esto en el PC del niño: Adultos, y luego Dejar que el PC de los padres maneje este.",
	"Linked! You can manage that PC from here now.":
		"¡Vinculado! Ya puedes manejar ese PC desde aquí.",
	"The game on that PC has closed.":
		"El juego de ese PC se cerró.",
	"The connection to that PC was lost.":
		"Se perdió la conexión con ese PC.",
	"Could not reach that PC. Is the game running there?":
		"No se pudo conectar con ese PC. ¿Está abierto el juego allí?",
	"You are managing this PC":
		"Estás manejando este PC",
	"Linked PCs":
		"PC vinculados",
	"Deleted islands":
		"Islas borradas",
	"Copy an island":
		"Copiar una isla",
	"Stop play":
		"Parar el juego",
	"Your PC":
		"Tu PC",
	"A parent's PC":
		"PC de los padres",
	"%s played there last":
		"Allí jugó %s",
	"No other PC is linked with this one yet.":
		"Todavía no hay ningún PC vinculado con este.",
	"Let a new PC join":
		"Dejar entrar un PC nuevo",
	"Shows a code here. Type it on the new PC.":
		"Muestra aquí un código. Escríbelo en el PC nuevo.",
	"The recycle bin is empty.":
		"La papelera está vacía.",
	"Click an island to bring it back.":
		"Haz clic en una isla para recuperarla.",
	"%d days left":
		"Quedan %d días",
	"There are already six islands. Which one goes to the recycle bin instead?":
		"Ya hay seis islas. ¿Cuál va a la papelera en su lugar?",
	"Open now":
		"Abierta ahora",
	"There are no islands on that PC yet.":
		"Todavía no hay islas en ese PC.",
	"Click an island to save a copy on this PC. The island stays where it is.":
		"Haz clic en una isla para guardar una copia en este PC. La isla se queda donde está.",
	"Saved: %s":
		"Guardada: %s",
	"Show the file":
		"Ver el archivo",
	"Pause in 2 minutes":
		"Pausar en 2 minutos",
	"The island is saved and sleeps until you wake it up, here or with the PIN on that PC.":
		"La isla se guarda y duerme hasta que la despiertes, aquí o con el PIN en ese PC.",
	"End in 2 minutes":
		"Terminar en 2 minutos",
	"The island is saved and the game closes. Children can start it again; to prevent that, use Pause.":
		"La isla se guarda y el juego se cierra. Los niños pueden abrirlo otra vez; para evitarlo, usa Pausar.",
	"Go on playing":
		"Seguir jugando",
	"The children can play again at once.":
		"Los niños pueden jugar otra vez enseguida.",
	"Close the game":
		"Cerrar el juego",
	"It stays paused when somebody starts it again.":
		"Sigue en pausa cuando alguien lo abra otra vez.",
	"Play is paused on that PC.":
		"El juego está en pausa en ese PC.",
	"Play pauses in %s. The children see a clock.":
		"El juego se pausa en %s. Los niños ven un reloj.",
	"The game closes in %s. The children see a clock.":
		"El juego se cierra en %s. Los niños ven un reloj.",
	"Dinner time? The children see a clock for 2 minutes and can finish.":
		"¿Hora de cenar? Los niños ven un reloj 2 minutos y pueden terminar.",
	"Remove the PC with this badge?":
		"¿Quitar el PC de este dibujo?",
	"It cannot visit or manage any more, until a grown-up links it again with a new code.":
		"Ya no podrá visitar ni manejar, hasta que un adulto lo vincule otra vez con un código nuevo.",
	"Type the PIN of the PC you are managing":
		"Escribe el PIN del PC que estás manejando",
	"Copying...":
		"Copiando...",
	"Somebody is playing on that island now.":
		"Alguien está jugando ahora en esa isla.",
	"That did not work. Nothing was changed.":
		"No funcionó. No se cambió nada.",
	"The island is back.":
		"La isla ha vuelto.",
	"That PC is removed.":
		"Ese PC ya no está vinculado.",
	"The children can play again.":
		"Los niños pueden jugar otra vez.",
	"The copy did not arrive in one piece. Try again.":
		"La copia no llegó entera. Prueba otra vez.",
	"The copy is saved on this PC.":
		"La copia está guardada en este PC.",
	"Two more minutes, then it is time to stop.":
		"Dos minutos más y paramos.",
	"Time to stop! Your island is saved.":
		"¡Hora de parar! Tu isla está guardada.",
	# The animals
	"Sheep": "La oveja",
	"Cow": "La vaca",
	"Pig": "El cerdito",
	"Chicken": "La gallina",
	"Rabbit": "El conejo",
	"Duck": "El pato",
	"Turtle": "La tortuga",
	"Crab": "El cangrejo",
	"Penguin": "El pingüino",
	"Fox": "El zorro",
	"Camel": "El camello",
	"Lizard": "La lagartija",
	# Sharing islands and linking PCs
	"%s is sharing an island. Press P to visit!":
		"%s está compartiendo una isla. ¡Pulsa P para visitarla!",
	"1.  On the other PC, open the game and click Link PC.\n2.  Type this code there:":
		"1.  En el otro PC, abre el juego y haz clic en Vincular PC.\n2.  Escribe allí este código:",
	"A PC with a code was found.":
		"Encontré un PC con un código.",
	"A friend is sharing an island!":
		"¡Un amigo está compartiendo una isla!",
	"Do this once for each new PC. Then all of them can play together.":
		"Haz esto una vez por cada PC nuevo. Después todos pueden jugar juntos.",
	"Every PC needs the newest version of the game.":
		"Todos los PCs necesitan la versión más nueva del juego.",
	"Full":
		"Está llena",
	"Grown-ups: link another PC":
		"Adultos: vincular otro PC",
	"It does not work":
		"No funciona",
	"Let the game through: Windows Security, Firewall, Allow an app through the firewall. Tick Private for BlockIsland. An antivirus may need the same.":
		"Deja pasar al juego: Seguridad de Windows, Firewall, Permitir una aplicación a través del firewall. Marca Privada para BlockIsland. Un antivirus puede necesitar lo mismo.",
	"Link another PC":
		"Vincular otro PC",
	"Linked! Both PCs can now visit each other. A new code is ready for the next PC.":
		"¡Vinculados! Los dos PCs ya pueden visitarse. Hay un código nuevo para el siguiente PC.",
	"Linked! From now on all your PCs know each other. No more codes.":
		"¡Vinculado! Desde ahora todos tus PCs se conocen. No hacen falta más códigos.",
	"Looking for the other PCs...":
		"Buscando los otros PCs...",
	"Looking there too. Go back and try again.":
		"También busco ahí. Vuelve atrás e inténtalo de nuevo.",
	"My island":
		"Mi isla",
	"Needs the new game":
		"Falta actualizar",
	"No PC shows a code right now. First open that page on the other PC.":
		"Ningún PC muestra un código ahora. Primero abre esa página en el otro PC.",
	"No PC shows a code yet...":
		"Todavía ningún PC muestra un código...",
	"No other PC found. Is the game open there?":
		"No encuentro otro PC. ¿Está abierto el juego allí?",
	"Nobody is sharing an island now.":
		"Nadie está compartiendo una isla ahora.",
	"Not linked yet":
		"Sin vincular",
	"Now your friends can visit you!":
		"¡Ahora tus amigos pueden visitarte!",
	"On a PC where you already play, press P and click Grown-ups: link another PC. It shows six numbers. Type them here.":
		"En un PC donde ya juegan, pulsa P y haz clic en Adultos: vincular otro PC. Muestra seis números. Escríbelos aquí.",
	"On the new PC, open the game, click Link PC and type this code:":
		"En el PC nuevo, abre el juego, haz clic en Vincular PC y escribe este código:",
	"Once is enough: after that, the new PC knows all your linked PCs, and children share and visit without a code or a PIN.":
		"Basta con una vez: después, el PC nuevo conoce a todos tus PCs vinculados, y los niños comparten y visitan sin código ni PIN.",
	"Only you can see this island.":
		"Solo tú ves esta isla.",
	"Open the game on both PCs, on the same Wi-Fi (not a guest network).":
		"Abre el juego en los dos PCs, con la misma Wi-Fi (no una red de invitados).",
	"Hello!":
		"¡Hola!",
	"I love it!":
		"¡Me encanta!",
	"Come to me!":
		"¡Ven conmigo!",
	"Look at this!":
		"¡Mira esto!",
	"Well done!":
		"¡Muy bien!",
	"Settings of the game":
		"Ajustes del juego",
	"Speed of the race cars":
		"Velocidad de los coches",
	"Calm":
		"Tranquila",
	"Fast":
		"Rápida",
	"Very fast":
		"Muy rápida",
	"Laps in a race":
		"Vueltas en una carrera",
	"Points for a challenge":
		"Puntos por un reto",
	"By age":
		"Según la edad",
	"The same for all":
		"Igual para todos",
	"Night on the islands":
		"Noche en las islas",
	"Yes":
		"Sí",
	"Always day":
		"Siempre de día",
	"By age: some challenges give the younger child more. The settings also go to the linked PCs, as soon as they meet.":
		"Según la edad: algunos retos dan más al niño más pequeño. Los ajustes también van a los PC vinculados, en cuanto se encuentran.",
	"Stop play on all PCs":
		"Parar el juego en todos los PC",
	"Pause or end play everywhere, after a clock of 2 minutes.":
		"Pausar o terminar el juego en todas partes, tras un reloj de 2 minutos.",
	"Yellow PCs take part. Click one to leave it out.":
		"Los PC en amarillo participan. Haz clic en uno para dejarlo fuera.",
	"The children see a clock. Then the island sleeps until you wake it up.":
		"Los niños ven un reloj. Después la isla duerme hasta que la despiertes.",
	"The children see a clock. Then the game saves and closes.":
		"Los niños ven un reloj. Después el juego guarda y se cierra.",
	"Done":
		"Hecho",
	"Other PIN: click":
		"Otro PIN: haz clic",
	"Wait half a minute":
		"Espera medio minuto",
	"No answer":
		"Sin respuesta",
	"Game not open":
		"Juego cerrado",
	"Type the PIN of that PC":
		"Escribe el PIN de ese PC",
	"Done on every PC you chose.":
		"Hecho en todos los PC elegidos.",
	"Not every PC did it. Look under its picture.":
		"No todos los PC lo hicieron. Mira debajo de su dibujo.",
	"Play time a day":
		"Tiempo de juego al día",
	"Choose for each child":
		"Elegir para cada niño",
	"Played today: %d min":
		"Ha jugado hoy: %d min",
	"Played today: %d min\nStill left: %d min":
		"Ha jugado hoy: %d min\nLe quedan: %d min",
	"Off":
		"No",
	"Somebody else plays":
		"Juega otra persona",
	"Play time a day, speed of the cars, laps, points and night.":
		"Tiempo de juego al día, velocidad de los coches, vueltas, puntos y noche.",
	"Minutes a day for each child, on all linked PCs together. Two minutes before the end they see a clock. Hours: at what times of the day they may play.":
		"Minutos al día para cada niño, sumando todos los PC vinculados. Dos minutos antes del final ven un reloj. Horario: a qué horas del día puede jugar.",
	"%d min today":
		"%d min hoy",
	"%d of %d min":
		"%d de %d min",
	"How many more minutes?":
		"¿Cuántos minutos más?",
	"They count from now, also after the hours of today. Two minutes before the end the clock comes again.":
		"Cuentan desde ahora, también fuera del horario de hoy. Dos minutos antes del final vuelve a salir el reloj.",
	"Hours:\non":
		"Horario:\nsí",
	"Hours:\noff":
		"Horario:\nno",
	"All day\ntoday":
		"Hoy, todo\nel día",
	"Not\ntoday":
		"Hoy\nno",
	"When %s may play":
		"Cuándo puede jugar %s",
	"Every week":
		"Cada semana",
	"At any time":
		"A cualquier hora",
	"Only at these times":
		"Solo a estas horas",
	"Only today":
		"Solo hoy",
	"Like every week":
		"Como siempre",
	"All day":
		"Todo el día",
	"Not today":
		"Hoy no",
	"The minutes a day still count.":
		"Los minutos al día siguen contando.",
	"No playing":
		"No se juega",
	"Now: may play":
		"Ahora: puede jugar",
	"Now: may play until %s":
		"Ahora: puede jugar hasta %s",
	"Now: may not play":
		"Ahora: no puede jugar",
	"Now: may not play until %s":
		"Ahora: no puede jugar hasta %s",
	"Add a time":
		"Añadir un horario",
	"Change this time":
		"Cambiar este horario",
	"From":
		"Desde",
	"Until":
		"Hasta",
	"On the yellow days. Click a day to add it or leave it out.":
		"Los días en amarillo. Haz clic en un día para ponerlo o quitarlo.",
	"Remove this time":
		"Quitar este horario",
	"Save":
		"Guardar",
	"Choose at least one day.":
		"Elige al menos un día.",
	"A day can have four times at most.":
		"Un día puede tener cuatro horarios como máximo.",
	"Monday":
		"Lunes",
	"Tuesday":
		"Martes",
	"Wednesday":
		"Miércoles",
	"Thursday":
		"Jueves",
	"Friday":
		"Viernes",
	"Saturday":
		"Sábado",
	"Sunday":
		"Domingo",
	"You can play again at %s":
		"Puedes volver a jugar a las %s",
	"You can play again tomorrow":
		"Puedes volver a jugar mañana",
	"You can play again tomorrow at %s":
		"Puedes volver a jugar mañana a las %s",
	"You can play again on %s at %s":
		"Puedes volver a jugar el %s a las %s",
	"From further back (Tab)":
		"Desde más atrás (Tab)",
	"See all of it (G)":
		"Verlo entero (G)",
	"Pick your colour!":
		"¡Elige tu color!",
	"Play together":
		"Jugar juntos",
	"Share island":
		"Compartir isla",
	"Show a code here":
		"Mostrar un código aquí",
	"Still nothing? This PC's address is %s. Type the address of the other PC here:":
		"¿Todavía nada? La dirección de este PC es %s. Escribe aquí la dirección del otro PC:",
	"Stop sharing":
		"Dejar de compartir",
	"Tell Windows that this Wi-Fi is your home: Settings, Network & internet, Wi-Fi, the properties of your network, Private network. Do this on every PC.":
		"Dile a Windows que esta Wi-Fi es la de tu casa: Configuración, Red e Internet, Wi-Fi, las propiedades de tu red, Red privada. Hazlo en cada PC.",
	"That island is not shared any more.":
		"Esa isla ya no se comparte.",
	"The code is on the other PC":
		"El código está en el otro PC",
	"The other PCs can NOT see this island.":
		"Los otros PCs NO pueden ver esta isla.",
	"The other PCs can see this island.":
		"Los otros PCs pueden ver esta isla.",
	"There is a new island to visit. Press P!":
		"Hay una isla nueva para visitar. ¡Pulsa P!",
	"These two PCs are not linked. Link this PC once more.":
		"Estos dos PCs no están vinculados. Vincula este PC otra vez.",
	"What can I do?":
		"¿Qué puedo hacer?",
	"When the PCs do not see each other":
		"Cuando los PCs no se ven",
	"Your friends' islands":
		"Las islas de tus amigos",
	# The blocks
	"Bottom rock": "Roca del fondo",
	"Grass": "La hierba",
	"Dirt": "La tierra",
	"Stone": "La piedra",
	"Sand": "La arena de la playa",
	"Water": "El agua del mar",
	"Tree trunk": "El tronco del árbol",
	"Leaves": "Las hojas",
	"Planks": "La madera",
	"Brick": "El ladrillo",
	"Red": "El color rojo",
	"Orange": "El color naranja",
	"Yellow": "El color amarillo",
	"Green": "El color verde",
	"Blue": "El color azul",
	"Purple": "El color morado",
	"Pink": "El color rosa",
	"White": "El color blanco",
	"Black": "El color negro",
	"Snow": "La nieve",
	"Ice": "El hielo",
	"Cactus": "El cactus",
	"Palm leaves": "Las hojas de la palmera",
	"Pine branches": "Las ramas del pino",
	"Road": "La carretera",
	"Chequered": "Los cuadros de la meta",
}


static func t(text: String) -> String:
	return SPANISH.get(text, extra.get(text, text)) if language == "es" else text


## The language after this one, for the button that switches.
static func next() -> String:
	var all := NAMES.keys()
	return all[(all.find(language) + 1) % all.size()]
