from django.urls import path

from .views import (
    InvigilatorDownloadLayoutPdfView,
    InvigilatorDownloadSeatingChartView,
    InvigilatorDownloadStudentListPdfView,
    InvigilatorHallLayoutView,
    InvigilatorMyHallView,
    InvigilatorStudentSearchView,
    InvigilatorStudentsView,
)

urlpatterns = [
    path('my-hall', InvigilatorMyHallView.as_view(), name='invigilator-my-hall-public'),
    path('hall-layout', InvigilatorHallLayoutView.as_view(), name='invigilator-hall-layout-public'),
    path('students', InvigilatorStudentsView.as_view(), name='invigilator-students-public'),
    path('search', InvigilatorStudentSearchView.as_view(), name='invigilator-search-public'),
    path(
        'download-seating-chart',
        InvigilatorDownloadSeatingChartView.as_view(),
        name='invigilator-download-seating-chart-public',
    ),
    path(
        'download-students-pdf',
        InvigilatorDownloadStudentListPdfView.as_view(),
        name='invigilator-download-students-pdf-public',
    ),
    path(
        'download-layout-pdf',
        InvigilatorDownloadLayoutPdfView.as_view(),
        name='invigilator-download-layout-pdf-public',
    ),
]
