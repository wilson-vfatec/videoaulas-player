import 'package:material_ui/material_ui.dart';

import 'package:iconsax_plus/iconsax_plus.dart';

import 'package:fladder/models/item_base_model.dart';
import 'package:fladder/models/items/photos_model.dart';
import 'package:fladder/models/items/watched_state.dart';
import 'package:fladder/theme.dart';
import 'package:fladder/util/humanize_duration.dart';
import 'package:fladder/util/localization_helper.dart';
import 'package:fladder/widgets/shared/status_card.dart';
import 'package:fladder/widgets/shared/alternar_selo.dart';
import 'package:fladder/models/items/item_shared_models.dart';

class SelectedPosterOverlay extends StatelessWidget {
  final ItemBaseModel poster;
  final BorderRadius radius;

  const SelectedPosterOverlay({
    required this.poster,
    required this.radius,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.15),
        border: Border.all(width: 3, color: Theme.of(context).colorScheme.primary),
        borderRadius: radius,
      ),
      clipBehavior: Clip.hardEdge,
      child: Stack(
        alignment: Alignment.topCenter,
        children: [
          Container(
            color: Theme.of(context).colorScheme.primary,
            width: double.infinity,
            child: Padding(
              padding: const EdgeInsets.all(2),
              child: Text(
                poster.name,
                maxLines: 2,
                textAlign: TextAlign.center,
                style: Theme.of(context)
                    .textTheme
                    .labelMedium
                    ?.copyWith(color: Theme.of(context).colorScheme.onPrimary, fontWeight: FontWeight.bold),
              ),
            ),
          )
        ],
      ),
    );
  }
}

class FavouriteOverlay extends StatelessWidget {
  const FavouriteOverlay({super.key});

  @override
  Widget build(BuildContext context) {
    return const Row(
      children: [
        StatusCard(
          color: Colors.red,
          child: Icon(
            IconsaxPlusBold.star,
            size: 21,
            color: Colors.red,
          ),
        ),
      ],
    );
  }
}

class ProgressOverlay extends StatelessWidget {
  final double progress;
  final double height;
  final EdgeInsets padding;

  const ProgressOverlay({
    required this.progress,
    this.height = 7.5,
    this.padding = const EdgeInsets.all(0),
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(height: 4),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 3).copyWith(bottom: 3).add(padding),
          child: Card(
            color: Colors.transparent,
            elevation: 3,
            shadowColor: Colors.transparent,
            child: LinearProgressIndicator(
              minHeight: height,
              backgroundColor: Theme.of(context).colorScheme.onPrimary.withValues(alpha: 0.5),
              value: progress / 100,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
        ),
      ],
    );
  }
}

class UnplayedWatchedOverlay extends StatelessWidget {
  final ItemBaseModel poster;
  final EdgeInsets padding;
  final void Function(UserData? novo)? aoMudar;

  const UnplayedWatchedOverlay({
    required this.poster,
    this.padding = const EdgeInsets.all(6),
    this.aoMudar,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final unplayedState = poster.watchedState(context.localized);
    if (unplayedState case Unplayed()) {
      return const SizedBox.shrink();
    }

    final selo = Align(
        alignment: Alignment.topRight,
        child: StatusCard(
          color: Theme.of(context).colorScheme.primaryContainer,
          child: Padding(
            padding: padding,
            child: switch (unplayedState) {
              PartiallyPlayed(:final label) => Text(
                  label,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.primary,
                    fontWeight: FontWeight.bold,
                    overflow: TextOverflow.visible,
                    fontSize: 13,
                    height: 1.5,
                  ),
                ),
              Played() => Icon(
                  Icons.check_rounded,
                  size: 20,
                  color: Theme.of(context).colorScheme.primary,
                ),
              Unplayed() => const SizedBox.shrink(),
            },
          ),
        ),
      );
    // videoaulas.online: o ✓ de assistida e clicavel (desmarca); o "parcial" continua so informativo
    if (unplayedState case Played()) {
      return Align(
        alignment: Alignment.topRight,
        child: AlternarSelo(item: poster, tipo: SeloTipo.assistido, aoMudar: aoMudar, child: selo),
      );
    }
    return IgnorePointer(child: selo);
  }
}

class VideoDurationOverlay extends StatelessWidget {
  final ItemBaseModel poster;
  final EdgeInsets padding;

  const VideoDurationOverlay({
    required this.poster,
    this.padding = const EdgeInsets.all(6),
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    if (poster.overview.runTime == null) return const SizedBox.shrink();
    if (!(poster is PhotoModel && (poster as PhotoModel).internalType == FladderItemType.video)) {
      return const SizedBox.shrink();
    }

    return Align(
      alignment: Alignment.topRight,
      child: Padding(
        padding: padding,
        child: Container(
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surface,
            borderRadius: FladderTheme.smallShape.borderRadius,
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Text(
                  poster.overview.runTime?.humanizeSmall ?? "",
                  style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: Theme.of(context).colorScheme.onSurface,
                      ),
                ),
                const SizedBox(width: 2),
                Icon(
                  Icons.play_arrow_rounded,
                  color: Theme.of(context).colorScheme.onSurface,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class InlineTitleOverlay extends StatelessWidget {
  final String title;

  const InlineTitleOverlay({
    required this.title,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topLeft,
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Text(
          title,
          style: Theme.of(context).textTheme.labelLarge?.copyWith(fontSize: 20, fontWeight: FontWeight.bold),
        ),
      ),
    );
  }
}

class BottomOverlaysContainer extends StatelessWidget {
  final bool showFavourite;
  final bool showProgress;
  final double progress;
  final double progressHeight;
  final FladderItemType itemType;
  final EdgeInsets progressPadding;
  final ItemBaseModel? item; // videoaulas.online: com item, a estrela de favorito e clicavel
  final void Function(UserData? novo)? aoMudar;

  const BottomOverlaysContainer({
    this.item,
    this.aoMudar,
    required this.showFavourite,
    required this.showProgress,
    required this.progress,
    this.progressHeight = 7.5,
    required this.itemType,
    this.progressPadding = const EdgeInsets.all(0),
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.bottomCenter,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (showFavourite)
            item == null
                ? const FavouriteOverlay()
                : Row(children: [
                    AlternarSelo(
                      item: item!,
                      tipo: SeloTipo.favorito,
                      aoMudar: aoMudar,
                      child: const StatusCard(
                        color: Colors.red,
                        child: Icon(IconsaxPlusBold.star, size: 21, color: Colors.red),
                      ),
                    ),
                  ]),
          if (showProgress && (progress > 0 && progress < 100) && itemType != FladderItemType.book)
            ProgressOverlay(
              progress: progress,
              height: progressHeight,
              padding: progressPadding,
            ),
        ],
      ),
    );
  }
}
