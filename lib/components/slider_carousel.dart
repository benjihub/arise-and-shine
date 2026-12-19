import 'dart:async';

import 'package:arise_and_shine/components/dot_indicators.dart';
import 'package:arise_and_shine/controllers/ministry_controller.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:carousel_slider/carousel_slider.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

class SliderCarousel extends StatefulWidget {
  const SliderCarousel({super.key});

  @override
  State<SliderCarousel> createState() => _SliderCarouselState();
}

class _SliderCarouselState extends State<SliderCarousel> {
  final CarouselSliderController _carouselController =
      CarouselSliderController();

  // Used while Firebase images are loading or when the collection is empty.
  final List<String> fallbackSliderImages = [
    'assets/images/slider1.jpg',
    'assets/images/slider2.jpg',
    'assets/images/slider3.jpg',
  ];

  int _selectedIndex = 0;
  bool _autoPlayEnabled = true; // Control auto-play state
  Timer? _resumeTimer; // Timer to resume auto-play after manual interaction

  @override
  void dispose() {
    _resumeTimer?.cancel();
    super.dispose();
  }

  void _handleManualInteraction() {
    // Pause auto-play when user manually swipes
    if (_autoPlayEnabled) {
      setState(() {
        _autoPlayEnabled = false;
      });
    }

    // Cancel existing timer
    _resumeTimer?.cancel();

    // Resume auto-play after 3 seconds of no interaction
    _resumeTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) {
        setState(() {
          _autoPlayEnabled = true;
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final ministryController = Get.find<MinistryController>();

    return Obx(() {
      final firebaseImages = ministryController.imageUrls
          .map((url) => url.trim())
          .where((url) => url.isNotEmpty)
          .toList();
      final sliderImages = firebaseImages.isNotEmpty
          ? firebaseImages
          : fallbackSliderImages;
      final activeIndex = _selectedIndex < sliderImages.length
          ? _selectedIndex
          : 0;

      return _buildCarousel(context, sliderImages, activeIndex);
    });
  }

  Widget _buildCarousel(
    BuildContext context,
    List<String> sliderImages,
    int activeIndex,
  ) {
    return LayoutBuilder(
      builder: (context, constraints) {
        // Keep the banner close to square so uploaded poster artwork is not
        // cropped. The square local slider assets use the same proportions.
        final double screenHeight = MediaQuery.of(context).size.height;
        final double statusBarHeight = MediaQuery.of(context).padding.top;
        final double maxCarouselHeight =
            (screenHeight - statusBarHeight) * 0.55;
        final double carouselHeight = constraints.maxWidth < maxCarouselHeight
            ? constraints.maxWidth
            : maxCarouselHeight;

        return SizedBox(
          height: carouselHeight,
          width: double.infinity,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              // Main carousel slider - no GestureDetector wrapper needed
              Positioned.fill(
                child: CarouselSlider(
                  items: sliderImages.map((imagePath) {
                    return _buildSlideItem(imagePath);
                  }).toList(),
                  carouselController: _carouselController,
                  options: CarouselOptions(
                    height: carouselHeight,
                    viewportFraction: 1.0,
                    // Auto-play controlled by state
                    autoPlay: _autoPlayEnabled,
                    enableInfiniteScroll: true,
                    enlargeCenterPage: false,
                    padEnds: false,
                    autoPlayInterval: const Duration(seconds: 5),
                    autoPlayAnimationDuration:
                        const Duration(milliseconds: 800),
                    autoPlayCurve: Curves.easeInOut,
                    // Enable manual scrolling with physics for smooth feel
                    scrollPhysics: const BouncingScrollPhysics(),
                    onPageChanged: (index, reason) {
                      setState(() {
                        _selectedIndex = index;
                      });

                      // Detect manual swipe and pause auto-play
                      if (reason == CarouselPageChangedReason.manual) {
                        _handleManualInteraction();
                      }
                    },
                  ),
                ),
              ),

              // Gradient overlay for better dot visibility (ignore pointer to allow touches through)
              Positioned.fill(
                child: IgnorePointer(
                  child: Container(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.transparent,
                          Colors.black.withValues(alpha: 0.2),
                          Colors.black.withValues(alpha: 0.5),
                        ],
                        stops: const [0.6, 0.85, 1.0],
                      ),
                    ),
                  ),
                ),
              ),

              // Dot indicators at the bottom
              Positioned(
                bottom: 20,
                left: 0,
                right: 0,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: List.generate(
                    sliderImages.length,
                    (index) {
                      return Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: DotIndicator(
                          isActive: index == activeIndex,
                          activeColor: Colors.white,
                          inActiveColor: Colors.white.withValues(alpha: 0.4),
                        ),
                      );
                    },
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildSlideItem(String imagePath) {
    final isRemoteImage = imagePath.startsWith('http://') ||
        imagePath.startsWith('https://');

    return Container(
      color: Colors.black,
      child: Center(
        child: isRemoteImage
            ? CachedNetworkImage(
                imageUrl: imagePath,
                // Preserve the complete uploaded artwork. Cropping posters
                // with BoxFit.cover can hide the title or bottom details.
                fit: BoxFit.contain,
                width: double.infinity,
                height: double.infinity,
                placeholder: (context, url) => const Center(
                  child: CircularProgressIndicator(color: Colors.white),
                ),
                errorWidget: (context, url, error) => const Center(
                  child: Icon(
                    Icons.broken_image_outlined,
                    color: Colors.white70,
                    size: 42,
                  ),
                ),
              )
            : Image.asset(
                imagePath,
                fit: BoxFit.contain,
                width: double.infinity,
                height: double.infinity,
              ),
      ),
    );
  }
}
