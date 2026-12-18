'use strict';
// Display strings only. Keep the English catalogue keys, option values and saved IDs stable.
function initCreatorLanguage(){
    const names={auto:'Automatic',en:'English',es:'Español','pt-BR':'Português',fr:'Français',de:'Deutsch'};
    const codes=Object.keys(names);
    const translations={
        "Reset cosmetics": ["Restaurar estilo","Redefinir estilo","Style initial","Stil zurücksetzen"],
        "Automatic": ["Automático","Automático","Automatique","Automatisch"],
        "Language": ["Idioma","Idioma","Langue","Sprache"],
        "Character selection": ["Selección de personaje","Seleção de personagem","Sélection du personnage","Charakterauswahl"],
        "Character creator": ["Creador de personajes","Criação de personagem","Création de personnage","Charakter erstellen"],
        "Spawn selection": ["Punto de inicio","Local de entrada","Lieu de départ","Startpunkt"],
        "Loading characters": ["Cargando personajes","Carregando personagens","Chargement des personnages","Charaktere werden geladen"],
        "Try again": ["Reintentar","Tentar novamente","Réessayer","Erneut versuchen"],
        "CHARACTERS": ["PERSONAJES","PERSONAGENS","PERSONNAGES","CHARAKTERE"],
        "Who’s playing?": ["¿Quién juega?","Quem vai jogar?","Qui joue ?","Wer spielt?"],
        "Choose spawn": ["Elegir destino","Escolher destino","Choisir le départ","Startpunkt wählen"],
        "Edit appearance": ["Editar apariencia","Editar aparência","Modifier le style","Aussehen ändern"],
        "Preview character": ["Ver personaje","Ver personagem","Aperçu","Vorschau"],
        "Front": ["Frente","Frente","De face","Vorne"],
        "First name": ["Nombre","Nome","Prénom","Vorname"],
        "Last name": ["Apellido","Sobrenome","Nom","Nachname"],
        "Description": ["Descripción","Descrição","Description","Beschreibung"],
        "A short biography": ["Biografía breve","Biografia curta","Courte biographie","Kurzbiografie"],
        "Shuffle": ["Aleatorio","Aleatório","Au hasard","Zufall"],
        "New character": ["Nuevo personaje","Novo personagem","Nouveau personnage","Neuer Charakter"],
        "Create character": ["Crear personaje","Criar personagem","Créer un personnage","Charakter erstellen"],
        "Choose an appearance": ["Elige un aspecto","Escolha uma aparência","Choisissez un style","Aussehen wählen"],
        "Choose an empty slot": ["Elige un espacio libre","Escolha uma vaga","Choisissez une place libre","Freien Platz wählen"],
        "Archived": ["Archivado","Arquivado","Archivé","Archiviert"],
        "Last used": ["Último usado","Último usado","Dernier choix","Zuletzt gespielt"],
        "Citizen": ["Ciudadano","Cidadão","Citoyen","Bürger"],
        "CITIZEN ID": ["ID DE CIUDADANO","ID DO CIDADÃO","ID CITOYEN","BÜRGER-ID"],
        "Remove character": ["Eliminar personaje","Remover personagem","Retirer le personnage","Charakter entfernen"],
        "This removes the character from play. Its slot stays reserved and its saved appearance is retained.": ["El personaje saldrá del juego. Se conservarán su espacio y su apariencia.","O personagem sairá do jogo. A vaga e a aparência serão mantidas.","Le personnage sera retiré du jeu. Sa place et son apparence seront conservées.","Der Charakter wird aus dem Spiel genommen. Platz und Aussehen bleiben erhalten."],
        "Cancel": ["Cancelar","Cancelar","Annuler","Abbrechen"],
        "ARRIVALS": ["LLEGADAS","CHEGADAS","ARRIVÉES","ANKUNFT"],
        "Where to?": ["¿Adónde vamos?","Para onde?","Où aller ?","Wohin?"],
        "Enter city": ["Entrar en la ciudad","Entrar na cidade","Entrer en ville","Stadt betreten"],
        "Back to characters": ["Volver a personajes","Voltar aos personagens","Retour aux personnages","Zurück zur Auswahl"],
        "ARRIVAL POINT": ["PUNTO DE LLEGADA","PONTO DE CHEGADA","POINT D’ARRIVÉE","ANKUNFTSORT"],
        "Character": ["Personaje","Personagem","Personnage","Charakter"],
        "Appearance": ["Apariencia","Aparência","Apparence","Aussehen"],
        "Body": ["Cuerpo","Corpo","Corps","Körper"],
        "Hair": ["Pelo","Cabelo","Cheveux","Haare"],
        "Hair & style": ["Pelo y estilo","Cabelo e estilo","Coiffure","Haar und Stil"],
        "Details": ["Detalles","Detalhes","Détails","Details"],
        "Clothing": ["Ropa","Roupas","Vêtements","Kleidung"],
        "Accessories": ["Accesorios","Acessórios","Accessoires","Accessoires"],
        "Women": ["Mujeres","Mulheres","Femmes","Frauen"],
        "Men": ["Hombres","Homens","Hommes","Männer"],
        "Male": ["Masculino","Masculino","Homme","Männlich"],
        "Female": ["Femenino","Feminino","Femme","Weiblich"],
        "Quick select": ["Selección rápida","Seleção rápida","Choix rapide","Schnellauswahl"],
        "Casual": ["Informal","Casual","Décontracté","Freizeit"],
        "Weekend": ["Fin de semana","Fim de semana","Week-end","Wochenende"],
        "Evening": ["Noche","Noite","Soirée","Abend"],
        "Sport": ["Deporte","Esporte","Sport","Sport"],
        "Street": ["Urbano","Urbano","Urbain","Street"],
        "Trail": ["Senderismo","Trilha","Randonnée","Wandern"],
        "City": ["Ciudad","Cidade","Ville","Stadt"],
        "All ages": ["Toda edad","Idades","Tous âges","Alle Alter"],
        "Young": ["Joven","Jovem","Jeune","Jung"],
        "Adult": ["Adulto","Adulto","Adulte","Erwachsen"],
        "Elder": ["Mayor","Idoso","Senior","Älter"],
        "Mixed": ["Mixto","Misto","Mixte","Gemischt"],
        "Unclassified": ["Sin clasificar","Sem classe","Non classé","Ohne Klasse"],
        "All roles": ["Roles","Funções","Rôles","Alle Rollen"],
        "All models": ["Modelos","Modelos","Modèles","Alle Modelle"],
        "With photo": ["Con foto","Com foto","Avec photo","Mit Foto"],
        "No photo": ["Sin foto","Sem foto","Sans photo","Ohne Foto"],
        "All pieces": ["Todas","Todas","Tout","Alle Teile"],
        "All styles": ["Estilos","Estilos","Styles","Alle Stile"],
        "Colours": ["Colores","Cores","Couleurs","Farben"],
        "Favourites": ["Favoritos","Favoritos","Favoris","Favoriten"],
        "Search NPC, job or model ID": ["Buscar NPC, trabajo o ID","Buscar NPC, profissão ou ID","Chercher PNJ, métier ou ID","NPC, Beruf oder Modell-ID"],
        "Search by name or colour": ["Buscar por nombre o color","Buscar por nome ou cor","Nom ou couleur","Nach Name oder Farbe suchen"],
        "No matches for this model.": ["Sin resultados para este modelo.","Sem resultados para este modelo.","Aucun résultat pour ce modèle.","Keine Treffer für dieses Modell."],
        "Previous": ["Anterior","Anterior","Précédent","Zurück"],
        "Next": ["Siguiente","Próximo","Suivant","Weiter"],
        "Before": ["Antes","Antes","Avant","Vorher"],
        "After": ["Después","Depois","Après","Nachher"],
        "Back": ["Volver","Voltar","Retour","Zurück"],
        "Undo": ["Deshacer","Desfazer","Annuler","Zurück"],
        "Redo": ["Rehacer","Refazer","Rétablir","Wiederholen"],
        "Finish": ["Terminar","Concluir","Terminer","Fertig"],
        "Done": ["Listo","Pronto","Terminé","Fertig"],
        "Reset": ["Restablecer","Redefinir","Réinitialiser","Zurücksetzen"],
        "Close": ["Cerrar","Fechar","Fermer","Schließen"],
        "Wearing": ["Ropa puesta","Em uso","Tenue","Angezogen"],
        "Remove all": ["Quitar todo","Remover tudo","Tout retirer","Alles ablegen"],
        "Reset outfit": ["Restaurar ropa","Restaurar roupa","Tenue initiale","Outfit zurücksetzen"],
        "Textures": ["Texturas","Texturas","Textures","Texturen"],
        "Face": ["Cara","Rosto","Visage","Gesicht"],
        "Upper body": ["Torso","Tronco","Buste","Oberkörper"],
        "Full body": ["Cuerpo entero","Corpo inteiro","Corps entier","Ganzkörper"],
        "Legs": ["Piernas","Pernas","Jambes","Beine"],
        "Feet": ["Pies","Pés","Pieds","Füße"],
        "Daylight": ["Luz","Luz","Lumière","Licht"],
        "Reset view": ["Restaurar vista","Restaurar visão","Vue initiale","Ansicht zurücksetzen"],
        "Drag to rotate": ["Arrastra para girar","Arraste para girar","Glisser pour tourner","Ziehen zum Drehen"],
        "Scroll to zoom": ["Rueda para ampliar","Role para ampliar","Molette pour zoomer","Scrollen zum Zoomen"],
        "Ctrl + Z to undo": ["Ctrl + Z para deshacer","Ctrl + Z para desfazer","Ctrl + Z pour annuler","Strg + Z für Zurück"],
        "Apply body changes": ["Aplicar cambios","Aplicar mudanças","Appliquer","Änderungen anwenden"],
        "Finish to save this body": ["Termina para guardar","Conclua para salvar","Terminez pour enregistrer","Zum Speichern abschließen"],
        "Body saved": ["Cuerpo guardado","Corpo salvo","Corps enregistré","Körper gespeichert"],
        "Tops": ["Camisetas","Blusas","Hauts","Oberteile"],
        "Shirts": ["Camisas","Camisas","Chemises","Hemden"],
        "Sweatshirts": ["Sudaderas","Moletons","Sweats","Sweatshirts"],
        "Hoodies": ["Con capucha","Com capuz","À capuche","Hoodies"],
        "Jackets": ["Chaquetas","Jaquetas","Vestes","Jacken"],
        "Vests": ["Chalecos","Coletes","Gilets","Westen"],
        "Dresses": ["Vestidos","Vestidos","Robes","Kleider"],
        "Mini dresses": ["Minivestidos","Minivestidos","Robes courtes","Minikleider"],
        "One-pieces": ["Monos","Macacões","Combinaisons","Einteiler"],
        "Leggings": ["Mallas","Leggings","Leggings","Leggings"],
        "Trousers": ["Pantalones","Calças","Pantalons","Hosen"],
        "Shorts": ["Pantalón corto","Shorts","Shorts","Shorts"],
        "Skirts": ["Faldas","Saias","Jupes","Röcke"],
        "Bras": ["Sujetadores","Sutiãs","Soutiens-gorge","BHs"],
        "Underwear": ["Ropa interior","Roupa íntima","Sous-vêtements","Unterwäsche"],
        "Shoes": ["Zapatos","Calçados","Chaussures","Schuhe"],
        "Socks": ["Calcetines","Meias","Chaussettes","Socken"],
        "Hats": ["Sombreros","Chapéus","Chapeaux","Hüte"],
        "Helmets": ["Cascos","Capacetes","Casques","Helme"],
        "Masks": ["Máscaras","Máscaras","Masques","Masken"],
        "Glasses": ["Gafas","Óculos","Lunettes","Brillen"],
        "Headphones": ["Auriculares","Fones","Casques audio","Kopfhörer"],
        "Necklaces": ["Collares","Colares","Colliers","Ketten"],
        "Watches": ["Relojes","Relógios","Montres","Uhren"],
        "Bracelets": ["Pulseras","Pulseiras","Bracelets","Armbänder"],
        "Rings": ["Anillos","Anéis","Bagues","Ringe"],
        "Earrings": ["Pendientes","Brincos","Boucles","Ohrringe"],
        "Gloves": ["Guantes","Luvas","Gants","Handschuhe"],
        "Bags": ["Bolsos","Bolsas","Sacs","Taschen"],
        "Hair colour": ["Color de pelo","Cor do cabelo","Couleur","Haarfarbe"],
        "Facial hair": ["Barba","Barba","Barbe","Bart"],
        "Beard colour": ["Color de barba","Cor da barba","Couleur barbe","Bartfarbe"],
        "Brows": ["Cejas","Sobrancelhas","Sourcils","Brauen"],
        "Chest hair": ["Vello pectoral","Pelos no peito","Pilosité","Brusthaar"],
        "Makeup": ["Maquillaje","Maquiagem","Maquillage","Make-up"],
        "Nails": ["Uñas","Unhas","Ongles","Nägel"],
        "Tattoos": ["Tatuajes","Tatuagens","Tatouages","Tattoos"],
        "Clothing Lab": ["Taller de ropa","Teste de roupa","Labo tenue","Kleidungstest"],
        "Face Lab": ["Taller facial","Teste facial","Labo visage","Gesichtstest"],
        "Part IDs": ["ID de piezas","IDs das peças","ID pièces","Teile-IDs"],
        "Body and clothing IDs": ["ID de cuerpo y ropa","IDs do corpo e roupa","Identifiants corps et tenue","Körper- und Kleidungs-IDs"],
        "Current": ["Actual","Atual","Actuel","Aktuell"],
        "Variation": ["Variante","Variação","Variante","Variante"],
        "Refresh": ["Actualizar","Atualizar","Actualiser","Aktualisieren"],
        "Scan all": ["Analizar todo","Escanear tudo","Tout analyser","Alle prüfen"],
        "Select report": ["Seleccionar informe","Selecionar relatório","Sélectionner le rapport","Bericht auswählen"],
        "Select all": ["Seleccionar todo","Selecionar tudo","Tout sélectionner","Alles wählen"],
        "Report": ["Informe","Relatório","Rapport","Bericht"],
        "Retry top": ["Reintentar","Tentar de novo","Réessayer","Erneut"],
        "Save note": ["Guardar nota","Salvar nota","Enregistrer","Notiz speichern"],
        "Unrated": ["Sin valorar","Sem nota","Non évalué","Unbewertet"],
        "Fits": ["Encaja","Serve","Compatible","Passt"],
        "Missing / clips": ["Falta / recorte","Falta / sobrepõe","Absent / coupe","Fehlt / überlappt"],
        "Unsure": ["Sin confirmar","Incerto","Incertain","Unsicher"],
        "ON NOW": ["EN USO","EM USO","PORTÉ","AKTIV"],
        "SELECTED": ["ELEGIDO","SELECIONADO","CHOISI","GEWÄHLT"],
        "TRYING": ["PROBANDO","TESTANDO","ESSAI","TEST"],
        "Original outfit": ["Ropa original","Roupa original","Tenue d’origine","Originaloutfit"],
        "Preparing character…": ["Preparando personaje…","Preparando personagem…","Préparation du personnage…","Charakter wird vorbereitet…"],
        "Build": ["Complexión","Porte","Silhouette","Statur"],
        "Chest": ["Pecho","Peito","Poitrine","Brust"],
        "Torso": ["Torso","Tronco","Buste","Rumpf"],
        "Arms": ["Brazos","Braços","Bras","Arme"],
        "Clothing · Base layer": ["Ropa · Base","Roupa · Base","Tenue · Base","Kleidung · Basis"],
        "Clothing · Tank layer": ["Ropa · Tirantes","Roupa · Regata","Tenue · Débardeur","Kleidung · Tanktop"],
        "Clothing · Mid layer": ["Ropa · Intermedia","Roupa · Meio","Tenue · Intermédiaire","Kleidung · Mitte"],
        "Clothing · Outer layer": ["Ropa · Exterior","Roupa · Externa","Tenue · Extérieur","Kleidung · Außen"],
        "Clothing · Dress layer": ["Ropa · Una pieza","Roupa · Peça única","Tenue · Une pièce","Kleidung · Einteiler"],
        "Clothing · Leggings layer": ["Ropa · Mallas","Roupa · Leggings","Tenue · Leggings","Kleidung · Leggings"],
        "VI:MP can equip a colour without changing how the hair looks.": ["VI:MP puede aplicar un color sin cambiar el aspecto del pelo.","A cor aplicada pelo VI:MP pode não aparecer no cabelo.","La couleur appliquée par VI:MP peut rester invisible.","Eine in VI:MP angewendete Haarfarbe kann unsichtbar bleiben."],
        "The character interface could not contact the game.": ["No se pudo contactar con el juego.","Falha ao conectar ao jogo.","Connexion au jeu impossible.","Keine Verbindung zum Spiel."],
        "These two garments cannot stay on together. Try another combination.": ["Estas prendas son incompatibles. Prueba otra combinación.","Essas peças são incompatíveis. Tente outra combinação.","Ces vêtements sont incompatibles. Essayez une autre combinaison.","Diese Teile passen nicht zusammen. Probiere eine andere Kombination."],
        "Previous look restored.": ["Aspecto anterior restaurado.","Visual anterior restaurado.","Apparence précédente rétablie.","Vorheriger Look wiederhergestellt."],
        "Underwear removal is disabled.": ["No se puede quitar la ropa interior.","Não é possível remover a roupa íntima.","Retrait des sous-vêtements désactivé.","Unterwäsche kann nicht abgelegt werden."],
        "Outfit changed. Check the refreshed layers.": ["Ropa modificada. Revisa las capas.","Roupa alterada. Confira as camadas.","Tenue modifiée. Vérifiez les couches.","Outfit geändert. Prüfe die Schichten."],
        "Language could not be saved.": ["No se pudo guardar el idioma.","Não foi possível salvar o idioma.","Impossible d’enregistrer la langue.","Sprache konnte nicht gespeichert werden."],
        "Saving body…": ["Guardando cuerpo…","Salvando corpo…","Enregistrement…","Körper wird gespeichert…"],
        "Saving outfit…": ["Guardando ropa…","Salvando roupa…","Enregistrement de la tenue…","Outfit wird gespeichert…"],
        "Outfit saved": ["Ropa guardada","Roupa salva","Tenue enregistrée","Outfit gespeichert"],
        "Finish to save a new model": ["Termina para guardar el modelo","Conclua para salvar o modelo","Terminez pour enregistrer le modèle","Zum Speichern des Modells abschließen"],
        "$1 of 5 slots used": ["$1 de 5 espacios usados","$1 de 5 vagas usadas","$1 place(s) sur 5","$1 von 5 Plätzen belegt"],
        "$1 choices": ["$1 opciones","$1 opções","$1 choix","$1 Optionen"],
        "$1 styles": ["$1 estilos","$1 estilos","$1 styles","$1 Stile"],
        "$1 colours": ["$1 colores","$1 cores","$1 couleurs","$1 Farben"],
        "Slot": ["Espacio","Vaga","Emplacement","Platz"],
        "Remove": ["Eliminar","Remover","Retirer","Entfernen"],
        "Applying": ["Aplicando","Aplicando","Application","Anwenden"],
        "Restoring": ["Restaurando","Restaurando","Restauration","Wiederherstellen"],
        "Removing": ["Quitando","Removendo","Retrait","Entfernen"],
        "Head leads": ["Pistas de cabeza","Pistas da cabeça","Pistes visage","Kopfhinweise"],
        "Accessory leads": ["Pistas de accesorios","Pistas de acessórios","Pistes accessoires","Zubehörhinweise"],
        "Unmapped": ["Sin asignar","Sem vínculo","Non attribué","Nicht zugeordnet"],
        "All controls": ["Todos los controles","Todos os controles","Tous les réglages","Alle Regler"],
        "With notes": ["Con notas","Com notas","Avec notes","Mit Notizen"],
        "Preview offset": ["Ajuste de vista","Ajuste de prévia","Décalage","Versatz"],
        "LOCAL PREVIEW": ["VISTA LOCAL","PRÉVIA LOCAL","APERÇU LOCAL","LOKALE VORSCHAU"],
        "Local observations only. Select the report and press Ctrl+C to share.": ["Solo notas locales. Selecciona el informe y pulsa Ctrl+C.","Apenas notas locais. Selecione o relatório e pressione Ctrl+C.","Notes locales. Sélectionnez le rapport et appuyez sur Ctrl+C.","Lokale Notizen. Bericht auswählen und Strg+C drücken."],
        "Inspect stock parts on a separate copy. Your preview stays unchanged.": ["Revisa piezas originales en una copia sin cambiar tu vista.","Confira as peças originais em uma cópia sem alterar a prévia.","Inspectez les pièces d’origine sur une copie sans modifier l’aperçu.","Originalteile an einer Kopie prüfen. Die Vorschau bleibt erhalten."],
        "Original": ["Original","Original","Origine","Original"],
        "Overall size": ["Tamaño general","Tamanho geral","Taille globale","Körpergröße"],
        "Breast size": ["Tamaño del busto","Tamanho dos seios","Volume de poitrine","Brustgröße"],
        "Breast height": ["Altura del busto","Altura dos seios","Hauteur de poitrine","Brusthöhe"],
        "Breast spacing": ["Separación del busto","Distância entre seios","Écart de poitrine","Brustabstand"],
        "Breast roundness": ["Redondez del busto","Formato dos seios","Galbe de poitrine","Brustrundung"],
        "Cleavage": ["Escote","Decote","Décolleté","Dekolleté"],
        "Chest height": ["Altura del pecho","Altura do peito","Hauteur du buste","Brustkorbhöhe"],
        "Belly roundness": ["Redondez del vientre","Formato da barriga","Rondeur du ventre","Bauchrundung"],
        "Waist fullness": ["Volumen de cintura","Volume da cintura","Tour de taille","Taillenumfang"],
        "Hip width": ["Ancho de caderas","Largura dos quadris","Largeur des hanches","Hüftbreite"],
        "Hip height": ["Altura de caderas","Altura dos quadris","Hauteur des hanches","Hüfthöhe"],
        "Glute size": ["Tamaño de glúteos","Tamanho dos glúteos","Volume des fessiers","Gesäßgröße"],
        "Biceps": ["Bíceps","Bíceps","Biceps","Bizeps"],
        "Triceps": ["Tríceps","Tríceps","Triceps","Trizeps"],
        "Chest fat": ["Grasa · pecho","Gordura · peito","Graisse · buste","Fett · Brust"],
        "Chest muscle": ["Músculo · pecho","Músculo · peito","Muscle · buste","Muskeln · Brust"],
        "Belly fat": ["Grasa · vientre","Gordura · abdômen","Graisse · ventre","Fett · Bauch"],
        "Belly muscle": ["Músculo · vientre","Músculo · abdômen","Muscle · ventre","Muskeln · Bauch"],
        "Waist fat": ["Grasa · cintura","Gordura · cintura","Graisse · taille","Fett · Taille"],
        "Waist muscle": ["Músculo · cintura","Músculo · cintura","Muscle · taille","Muskeln · Taille"],
        "Hip fat": ["Grasa · cadera","Gordura · quadril","Graisse · hanches","Fett · Hüfte"],
        "Hip muscle": ["Músculo · cadera","Músculo · quadril","Muscle · hanches","Muskeln · Hüfte"],
        "Glute fat": ["Grasa · glúteos","Gordura · glúteos","Graisse · fessiers","Fett · Gesäß"],
        "Glute muscle": ["Músculo · glúteos","Músculo · glúteos","Muscle · fessiers","Muskeln · Gesäß"],
        "Thigh fat": ["Grasa · muslo","Gordura · coxa","Graisse · cuisses","Fett · Oberschenkel"],
        "Thigh muscle": ["Músculo · muslo","Músculo · coxa","Muscle · cuisses","Muskeln · Oberschenkel"],
        "Calf fat": ["Grasa · pantorrilla","Gordura · panturrilha","Graisse · mollets","Fett · Wade"],
        "Calf muscle": ["Músculo · pantorrilla","Músculo · panturrilha","Muscle · mollets","Muskeln · Wade"],
        "Shoulder fat": ["Grasa · hombro","Gordura · ombro","Graisse · épaules","Fett · Schulter"],
        "Shoulder muscle": ["Músculo · hombro","Músculo · ombro","Muscle · épaules","Muskeln · Schulter"],
        "Upper arm fat": ["Grasa · brazo","Gordura · braço","Graisse · bras","Fett · Oberarm"],
        "Upper arm muscle": ["Músculo · brazo","Músculo · braço","Muscle · bras","Muskeln · Oberarm"],
        "Forearm fat": ["Grasa · antebrazo","Gordura · antebraço","Graisse · avant-bras","Fett · Unterarm"],
        "Forearm muscle": ["Músculo · antebrazo","Músculo · antebraço","Muscle · avant-bras","Muskeln · Unterarm"],
        "Back fat": ["Grasa · espalda","Gordura · costas","Graisse · dos","Fett · Rücken"],
        "Back muscle": ["Músculo · espalda","Músculo · costas","Muscle · dos","Muskeln · Rücken"],
        "Neck fat": ["Grasa · cuello","Gordura · pescoço","Graisse · cou","Fett · Nacken"],
        "Neck muscle": ["Músculo · cuello","Músculo · pescoço","Muscle · cou","Muskeln · Nacken"]
    };
    let choice='auto',launcher='',language='en',revision=0;
    const picker=document.getElementById('languagePicker');
    const old=new WeakMap();
    const lookup=s=>translations[s]?.[codes.indexOf(language)-2]||s;
    function translate(source){
        if(language==='en')return source;
        const s=source.trim().replace(/\s+/g,' ');
        if(!s)return source;
        let result=lookup(s);
        if(result===s){
            const amount=s.match(/^(\d+) (of 5 slots used|choices|styles|colours)$/);
            const slots=s.match(/^(\d+) of (\d+) slots used$/);
            if(slots)result=lookup('$1 of 5 slots used').replace('5',slots[2]).replace('$1',slots[1]);
            else if(amount)result=lookup('$1 '+amount[2]).replace('$1',amount[1]);
            else if(/^Remove .+\?$/.test(s))result=lookup('Remove')+s.slice(6);
            else if(s.endsWith(' Previous look restored.'))result=lookup(s.slice(0,-24).trim())+' '+lookup('Previous look restored.');
            else result=s.split(/( · | \/ | [→›]|^[←↶↷] )/).map(part=>{
                const m=part.match(/^(Citizen|Slot|CITIZEN ID) (\d+)$/);
                return m?lookup(m[1])+' '+m[2]:lookup(part);
            }).join('');
        }
        return result===s?source:source.replace(source.trim(),()=>result);
    }
    // New catalogue pages are built on demand. Only visit nodes changed by the UI.
    function localise(node){
        if(node.nodeType===3){
            const parent=node.parentElement;
            if(!parent||parent.closest('script,style,textarea,#languagePicker,#characterName,#characterBio,#spawnCharacter,#editorSlot,#mapName,#textureName,.arrivalCard:not(.vacant) .arrivalName,.caption,.layerName,[translate=no]'))return;
            const record=old.get(node);
            const input=record&&record.output===node.data?record.input:node.data;
            const output=translate(input);
            if(output!==node.data){
                if(parent.tagName==='OPTION'&&!parent.hasAttribute('value'))parent.value=parent.value;
                old.set(node,{input,output});
                node.data=output;
            }
        }else if(node.nodeType===1){
            if(node.placeholder){
                const record=old.get(node);
                const input=record&&record.output===node.placeholder?record.input:node.placeholder;
                const output=translate(input);
                if(output!==node.placeholder){old.set(node,{input,output});node.placeholder=output}
            }
            for(const child of node.childNodes)localise(child);
        }
    }
    const observer=new MutationObserver(changes=>{
        for(const change of changes){
            if(change.type==='childList'){for(const node of change.addedNodes)localise(node)}
            else localise(change.target);
        }
    });
    function draw(){
        observer.disconnect();
        const tag=String(launcher).toLowerCase().split(/[-_]/)[0];
        language=choice==='auto'?(codes.slice(1).find(k=>k.toLowerCase().split('-')[0]===tag)||'en'):choice;
        document.documentElement.lang=language;
        picker.querySelector('output').textContent=choice==='auto'?lookup('Automatic')+' · '+language.slice(0,2).toUpperCase():names[language];
        picker.setAttribute('aria-label',lookup('Language'));
        picker.querySelector('button[data-step="0"]').title=lookup('Automatic');
        localise(document.body);
        if(language!=='en')observer.observe(document.body,{childList:true,subtree:true,characterData:true,attributes:true,attributeFilter:['placeholder']});
    }
    let pending=Promise.resolve();
    for(const b of picker.querySelectorAll('button'))b.onclick=()=>{
        const step=Number(b.dataset.step);
        choice=step?codes[(codes.indexOf(choice)+step+codes.length)%codes.length]:'auto';
        const requested=choice,id=++revision;
        draw();
        if(typeof GetParentResourceName!=='function')return;
        pending=pending.then(async()=>{
            try{
                const result=await post('creatorLanguage',{choice:requested});
                if(!result.ok)throw Error();
                launcher=result.launcher;
                if(id===revision)draw();
            }catch{if(id===revision)status('Language could not be saved.')}
        });
    };
    draw();
    if(typeof GetParentResourceName==='function')post('creatorLanguage',{}).then(result=>{
        if(!result.ok||revision)return;
        launcher=result.launcher;
        choice=codes.includes(result.choice)?result.choice:'auto';
        draw();
    }).catch(()=>{});
    return {translate};
}
