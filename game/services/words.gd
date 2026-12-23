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
	"The other PC can now visit whenever this island is open.":
		"El otro PC ya puede venir siempre que esta isla esté abierta.",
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
	"On the other PC, a grown-up needs to show a new code first.":
		"Antes, un adulto tiene que mostrar un código nuevo en el otro PC.",
	"This PC needs a new code from the other PC.":
		"Este PC necesita un código nuevo del otro PC.",
	"Linked! The players of the other PC are here now.":
		"¡Vinculado! Ya están aquí los jugadores del otro PC.",
	"Link\nPC":
		"Vincular\nPC",
	"Link this PC with another one":
		"Vincular este PC con otro",
	"1.  On the other PC, open an island and press P. Click the lock and type the PIN.\n2.  Click the badge of that PC here, then type the code it shows.":
		"1.  En el otro PC, abre una isla y pulsa P. Haz clic en el candado y escribe el PIN.\n2.  Haz clic aquí en el dibujo de ese PC y escribe el código que muestra.",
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
	"Let another PC visit this island":
		"Dejar que otro PC visite esta isla",
	"1.  On the other PC, press P and click this badge.\n2.  Type this code there:":
		"1.  En el otro PC, pulsa P y haz clic en este dibujo.\n2.  Escribe allí este código:",
	"New code":
		"Código nuevo",
	"Each PC needs this once. PCs allowed so far: %d":
		"Cada PC lo necesita una sola vez. PC con permiso: %d",
	"Badge not showing on the other PC? Open this page there and type this PC's address: %s":
		"¿No sale el dibujo en el otro PC? Abre allí esta página y escribe la dirección de este PC: %s",
	"(not on a network)":
		"(sin conexión a una red)",
	"Look there too":
		"Buscar ahí también",
	"Works for one PC, for %d more seconds":
		"Sirve para un PC, durante %d segundos más",
	"This code has ended. Click New code.":
		"Este código ya no sirve. Haz clic en Código nuevo.",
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
